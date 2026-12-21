#!/usr/bin/env python3
"""A stand-in for vast.ai's CLI, ssh and scp, so tests/assets/test_asset_pipeline.gd
can run vast_session.py's up, status and down without an account, a key or
money (#86). Not for real use.

    RPG_VASTAI="python3 -I fake_vast.py vastai"
    RPG_SSH="python3 -I fake_vast.py ssh"  RPG_SCP="python3 -I fake_vast.py scp"

It keeps its instances in $FAKE_VAST_DIR/instances.json and appends every
call to $FAKE_VAST_DIR/calls.jsonl. Instance n (counting from 1) gets id
1000 + n and SSH port 20000 + n. Settings:

- FAKE_CHECK_FAIL: the instances (1, 2, ...) whose machine check fails, as a
  comma list;
- FAKE_KILL_IN_CHECK: the instances whose machine check sends SIGTERM to
  its caller (vast_session.py up), then hangs;
- FAKE_UNARMED: the instances whose dead-man switch never arms;
- FAKE_SHOW_FAIL: the instances `show instance` fails on (a CLI error, which
  up counts against the machine);
- FAKE_SHOW_GARBLED: the instances `show instance` answers nonsense for (an
  error in vast_session.py itself);
- FAKE_OFFERS: a JSON file of offers, instead of the built-in ones;
- FAKE_CREDIT: the credit `show user` reports (default 12.34); "fail" makes
  `show user` fail, "none" leaves the credit out of its answer;
- FAKE_DESTROY_IGNORED: the instances `destroy instance` answers as done
  for, and leaves running;
- FAKE_DESTROY_FAIL_FIRST: the instances whose first `destroy instance`
  fails (a CLI error); the next one destroys them;
- FAKE_DESTROY_PROMPTS_ANYWAY: anything but empty makes `destroy instance`
  ask to confirm even with -y (a CLI that changed its flag);
- FAKE_INSTANCES_ERROR: anything but empty makes `show instances` answer an
  error object instead of the list.

Like vast.ai's CLI 1.14.0 (#157), `destroy instance ID` asks "Are you sure
...? [y/N]" on stdin unless it is given -y (or --yes), and on EOF or any
answer but y prints "Aborted." and exits 0, destroying nothing. With -y and
--raw it prints nothing.
"""

import json
import os
import signal
import sys
import time

DIR = os.environ.get("FAKE_VAST_DIR", ".")
INSTANCES = os.path.join(DIR, "instances.json")

OFFERS = [
    {"id": 101, "machine_id": 1, "gpu_name": "RTX 4090", "num_gpus": 1, "dph_total": 0.42, "reliability": 0.995,
     "inet_down": 2000, "inet_down_cost": 0.003, "inet_up_cost": 0.003},
    {"id": 102, "machine_id": 2, "gpu_name": "RTX 5090", "num_gpus": 1, "dph_total": 0.30, "reliability": 0.999,
     "inet_down": 2000, "inet_down_cost": 0.0, "inet_up_cost": 0.0},
    {"id": 103, "machine_id": 3, "gpu_name": "RTX 4090", "num_gpus": 1, "dph_total": 0.45, "reliability": 0.993,
     "inet_down": 1500, "inet_down_cost": 0.0, "inet_up_cost": 0.0},
    {"id": 104, "machine_id": 4, "gpu_name": "L40S", "num_gpus": 1, "dph_total": 0.80, "reliability": 0.997,
     "inet_down": 3000, "inet_down_cost": 0.001, "inet_up_cost": 0.001},
    {"id": 105, "machine_id": 5, "gpu_name": "RTX 3090", "num_gpus": 1, "dph_total": 0.15, "reliability": 0.999,
     "inet_down": 2000, "inet_down_cost": 0.0, "inet_up_cost": 0.0},
    {"id": 106, "machine_id": 6, "gpu_name": "H100 SXM", "num_gpus": 1, "dph_total": 2.40, "reliability": 0.999,
     "inet_down": 5000, "inet_down_cost": 0.0, "inet_up_cost": 0.0},
]


def load():
    try:
        with open(INSTANCES) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"next": 1, "instances": []}


def save(data):
    with open(INSTANCES, "w") as f:
        json.dump(data, f)


def listed(name):
    return [int(n) for n in os.environ.get(name, "").split(",") if n.strip()]


def out(value):
    print(json.dumps(value))
    return 0


def vastai(args):
    data = load()
    words = [a for a in args if a != "--raw"]
    if words[:2] == ["search", "offers"]:
        if os.environ.get("FAKE_OFFERS"):
            with open(os.environ["FAKE_OFFERS"]) as f:
                return out(json.load(f))
        return out(OFFERS)
    if words[:2] == ["create", "instance"]:
        offer = next(o for o in OFFERS if o["id"] == int(words[2]))
        n = data["next"]
        data["next"] += 1
        opts = dict(zip(words[3::1], words[4::1]))
        data["instances"].append({
            "id": 1000 + n, "n": n, "label": opts.get("--label"), "image": opts.get("--image"),
            "disk": opts.get("--disk"), "onstart": opts.get("--onstart-cmd"), "gpu_name": offer["gpu_name"],
            "dph_total": offer["dph_total"], "actual_status": "running", "intended_status": "running",
            "ssh_host": "ssh.fake.invalid", "ssh_port": 20000 + n, "start_date": time.time()})
        save(data)
        return out({"success": True, "new_contract": 1000 + n})
    if words[:2] == ["show", "instances"]:
        if os.environ.get("FAKE_INSTANCES_ERROR"):
            return out({"success": False, "error": "the fake API is busy"})
        return out(data["instances"])
    if words[:2] == ["show", "instance"]:
        found = [i for i in data["instances"] if i["id"] == int(words[2])]
        if not found:
            print("error: no such instance", file=sys.stderr)
            return 1
        if found[0]["n"] in listed("FAKE_SHOW_FAIL"):
            print("Traceback: the fake CLI broke", file=sys.stderr)
            return 1
        if found[0]["n"] in listed("FAKE_SHOW_GARBLED"):
            return out("not an instance")
        return out(found[0])
    if words[:2] == ["destroy", "instance"]:
        yes = "-y" in words or "--yes" in words
        iid = int([w for w in words[2:] if w not in ("-y", "--yes")][0])
        if not yes or os.environ.get("FAKE_DESTROY_PROMPTS_ANYWAY"):
            try:
                answer = input(f"Are you sure you want to destroy instance {iid}? This is irreversible and will "
                               "delete all data. [y/N] ").strip().lower()
            except (EOFError, KeyboardInterrupt):
                print("\nAborted.")
                return 0
            if answer != "y":
                print("Aborted.")
                return 0
        found = [i for i in data["instances"] if i["id"] == iid]
        n = found[0]["n"] if found else None
        if n in listed("FAKE_DESTROY_FAIL_FIRST"):
            tries = data.setdefault("destroy_tries", {})
            tries[str(iid)] = tries.get(str(iid), 0) + 1
            save(data)
            if tries[str(iid)] == 1:
                print("error: 502 Bad Gateway", file=sys.stderr)
                return 1
        if n in listed("FAKE_DESTROY_IGNORED"):
            return 0
        data["instances"] = [i for i in data["instances"] if i["id"] != iid]
        save(data)
        return 0
    if words[:2] == ["show", "user"]:
        credit = os.environ.get("FAKE_CREDIT", "12.34")
        if credit == "fail":
            print("error: 401 Unauthorized", file=sys.stderr)
            return 1
        if credit == "none":
            return out({"username": "fake"})
        return out({"username": "fake", "credit": float(credit)})
    print(f"fake vastai: unknown command {words}", file=sys.stderr)
    return 2


def ssh(args):
    n = int(args[args.index("-p") + 1]) - 20000
    remote = args[-1]
    if "instance_check.sh" in remote:
        if n in listed("FAKE_KILL_IN_CHECK"):
            open(os.path.join(DIR, "killed_in_check"), "w").close()
            os.kill(os.getppid(), signal.SIGTERM)
            time.sleep(60)
        if n in listed("FAKE_CHECK_FAIL"):
            print("check: ok: GPU NVIDIA GeForce RTX 4090 (rented as 4090)")
            print("check: FAILED: memory: the same data hashed differently")
            return 1
        print("check: ok: GPU NVIDIA GeForce RTX 4090 (rented as 4090)")
        print("check: PASSED")
        return 0
    if "rpg-deadman" in remote:
        if n in listed("FAKE_UNARMED"):
            print("NOT ARMED: no CONTAINER_ID or CONTAINER_API_KEY in the environment")
            return 1
        print(f"2026-12-15 10:00:00 armed: destroys instance {1000 + n} at 2026-12-15 14:00:00 UTC")
        print("RPG_DEADMAN_ALIVE")
        return 0
    return 0


def main():
    tool, args = sys.argv[1], sys.argv[2:]
    os.makedirs(DIR, exist_ok=True)
    with open(os.path.join(DIR, "calls.jsonl"), "a") as f:
        f.write(json.dumps([tool] + args) + "\n")
    if tool == "vastai":
        return vastai(args)
    if tool == "ssh":
        return ssh(args)
    return 0  # scp


if __name__ == "__main__":
    sys.exit(main())
