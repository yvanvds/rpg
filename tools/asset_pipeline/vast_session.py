#!/usr/bin/env python3
"""Unattended GPU sessions on vast.ai for the AI asset pipeline (#86):
rents, checks and destroys one instance, within a budget and a duration the
owner approved for the session. docs/ASSET_PIPELINE.md is the runbook.

    python3 tools/asset_pipeline/vast_session.py [--dry-run] up --budget USD --max-hours H [--min-credit USD]
    python3 tools/asset_pipeline/vast_session.py status
    python3 tools/asset_pipeline/vast_session.py down

It runs on the owner's machine, through vast.ai's own CLI (`vastai`), which
reads the API key from its config (~/.config/vastai/vast_api_key) or from
$VAST_API_KEY. This tool never reads, passes, prints or stores the key.

up refuses to run without both --budget and --max-hours. It then reads the
account's credit and refuses, renting nothing, when the credit can't be read,
is below the floor (--min-credit, $5 by default) or is below the budget: with
automatic top-up off, an empty account stops instances mid-work and keeps
billing their disk (#105). It searches the
offers (a GPU on the runbook's list, one GPU, reliability >= 0.99, a
verified host, >= 1 Gb/s download, room for the disk) and keeps those whose
estimated cost (the price an hour, disk included, times the hours left, plus
downloading the setup and uploading the results at the offer's bandwidth
prices) fits what is left of the budget. It rents the cheapest with the
CUDA 12.4 image, SSH and a dead-man switch (deadman.sh) in its on-start
command, which destroys the instance itself at the session's deadline (start
+ --max-hours) whatever happens here. Once it runs, up copies
instance_check.sh and memcheck.sh to it and runs them (GPU and VRAM, nvcc,
free disk, memory integrity), and checks the switch is armed. A machine that
fails is destroyed and the next offer tried, at most three machines and
within the budget. On success it prints the SSH host and port and leaves the
instance running for the session's work; `down` ends it.

up destroys the instance it rented on every failure, on an error in this
tool and on Ctrl-C (or SIGTERM, SIGHUP). down destroys every instance
labelled as this pipeline's and waits until vast.ai no longer lists them; it
is safe to run again. Every destroy is `vastai destroy instance ID -y` (the
CLI asks to confirm without -y, and aborts on the closed stdin: #157),
asked up to three times, and then confirmed by the instance list: an
instance still listed after three minutes is reported as NOT DESTROYED, and
the command fails. A CLI that asks to confirm in spite of -y fails it at
once. status lists them, how long they have run and what they have cost so
far, and warns about stopped ones, which still bill their disk.

--dry-run needs no CLI and no key, and rents nothing: it prints the filters,
the price cap, the steps and the dead-man switch's command.

The session's state (instance id, address, deadline, budget; never the key)
is in $RPG_VAST_STATE (default ~/.cache/rpg-asset-pipeline/vast_session).
For the tests, RPG_VASTAI, RPG_SSH and RPG_SCP replace the commands it runs
(fake_vast.py stands in for all three), RPG_VAST_POLL sets the seconds
between polls and RPG_VAST_DOWN_TIMEOUT how long a destroy is waited for.
Standard library only.
"""

import argparse
import base64
import gzip
import json
import os
import shlex
import signal
import subprocess
import sys
import time

PROG = "vast_session.py"
HERE = os.path.dirname(os.path.abspath(__file__))
DEADMAN = os.path.join(HERE, "deadman.sh")
CHECK_SCRIPTS = [os.path.join(HERE, "instance_check.sh"), os.path.join(HERE, "memcheck.sh")]

# Every instance this tool rents carries this label; status and down go by it.
LABEL = "rpg-asset-pipeline"
IMAGE = "vastai/pytorch:cuda-12.4.1-auto"
# Rented disk, and the free space instance_check.sh then requires: 150 GB
# free (the setup needs about 120) on a disk the image also sits on.
DISK_GB = 170
MIN_FREE_GB = 150
MIN_VRAM_MB = 23000
MIN_RELIABILITY = 0.99
MIN_INET_DOWN_MBPS = 1000
# The GPUs the runbook allows, by the model part of their name: compute
# capability 7.x to 9.0, as PyTorch 2.6 on CUDA 12.4 needs, so never a
# 50-series card.
GPU_MODELS = ["4090", "L40S", "A6000", "A100", "H100"]
# What a session moves over the instance's metered link: the setup downloads
# about 59 GB of weights (setup_instance.sh's MODELS) and 20 GB of
# environment; the results fetched home are a few GB. A machine that fails
# its checks has pulled only the image.
DOWNLOAD_GB = 80
UPLOAD_GB = 10
FAILED_DOWNLOAD_GB = 15
MAX_MACHINES = 3
# Rentals that fail before a machine exists (the offer was taken meanwhile)
# don't count as machines, but are limited too.
MAX_RENTS = 8
# up rents nothing when the account's credit is below this (or below the
# session's budget); --min-credit changes it, never below 0.
MIN_CREDIT = 5.0
# Don't rent with less than this left before the deadline.
MIN_HOURS_LEFT = 0.1
RUN_TIMEOUT_S = 20 * 60
SSH_TIMEOUT_S = 5 * 60
ARM_TIMEOUT_S = 2 * 60
DOWN_TIMEOUT_S = 3 * 60
# How many times destroying an instance is asked for, spread over
# DOWN_TIMEOUT_S, before up or down gives up on it and says so.
DESTROY_TRIES = 3
# What the vastai CLI prints when it asked for a confirmation and got none:
# 1.14.0 asks before every destroy unless it is given -y (#157), and answers
# EOF on stdin with "Aborted." and exit code 0.
REFUSED_MARKS = ("Aborted.", "[y/N]", "[y/n]", "Are you sure")
REMOTE_CHECK_DIR = "/root/rpg_check"
REMOTE_DEADMAN = "/root/rpg_deadman.sh"
DEADMAN_LOG = "/root/rpg-deadman.log"
DEADMAN_PID = "/root/rpg-deadman.pid"
ARMED_MARK = "RPG_DEADMAN_ALIVE"
# Where vastai keeps its key; this tool only checks one is there.
KEY_FILES = ["vastai/vast_api_key"]
LEGACY_KEY_FILE = "~/.vast_api_key"


def say(message=""):
    print(f"{PROG}: {message}" if message else "", flush=True)


class SessionError(Exception):
    pass


class PromptRefused(SessionError):
    """The vastai CLI asked for a confirmation, read none, and did nothing."""


class Interrupted(BaseException):
    pass


def _on_signal(signum, _frame):
    raise Interrupted(signal.Signals(signum).name)


def state_dir():
    return os.path.expanduser(os.environ.get("RPG_VAST_STATE") or "~/.cache/rpg-asset-pipeline/vast_session")


def state_path():
    return os.path.join(state_dir(), "session.json")


def load_state():
    try:
        with open(state_path()) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_state(state):
    os.makedirs(state_dir(), exist_ok=True)
    tmp = state_path() + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, state_path())


def clear_state():
    try:
        os.remove(state_path())
    except FileNotFoundError:
        pass


def poll_s():
    return float(os.environ.get("RPG_VAST_POLL", "10"))


def down_timeout_s():
    return float(os.environ.get("RPG_VAST_DOWN_TIMEOUT", DOWN_TIMEOUT_S))


def command(name, default):
    return shlex.split(os.environ.get(name) or default)


def hours_text(hours):
    minutes = max(0, int(round(hours * 60)))
    return f"{minutes // 60} h {minutes % 60:02d} min"


def utc_text(epoch):
    return time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime(epoch))


# --- what to rent ---------------------------------------------------------

def search_query(price_cap):
    return (f"compute_cap>=700 compute_cap<=900 num_gpus=1 reliability>={MIN_RELIABILITY} "
            f"disk_space>={DISK_GB} inet_down>={MIN_INET_DOWN_MBPS} verified=true rentable=true "
            f"dph<={price_cap:.3f}")


def gpu_model(name):
    """The GPU_MODELS entry an offer's gpu_name is, or None."""
    words = (name or "").upper().replace("_", " ").replace("-", " ").split()
    for model in GPU_MODELS:
        if any(word.startswith(model.upper()) for word in words):
            return model
    return None


def price(offer):
    return float(offer.get("dph_total") or offer.get("dph") or 0)


def estimate(offer, hours, download_gb=DOWNLOAD_GB):
    return (price(offer) * hours + float(offer.get("inet_down_cost") or 0) * download_gb
            + float(offer.get("inet_up_cost") or 0) * UPLOAD_GB)


def offer_text(offer):
    return (f"offer {offer.get('id')}: {offer.get('gpu_name')} on machine {offer.get('machine_id')}, "
            f"${price(offer):.3f}/h, reliability {float(offer.get('reliability') or offer.get('reliability2') or 0):.3f}, "
            f"{float(offer.get('inet_down') or 0):.0f} Mb/s down")


def onstart_command(deadline):
    """The on-start command that arms the dead-man switch: deadman.sh (its
    comments left out, gzipped, base64) written to the instance and run in
    the background."""
    with open(DEADMAN) as f:
        lines = f.read().splitlines()
    body = [lines[0]] + [line for line in lines[1:] if line.strip() and not line.lstrip().startswith("#")]
    packed = base64.b64encode(gzip.compress(("\n".join(body) + "\n").encode(), mtime=0)).decode()
    return (f"echo {packed} | base64 -d | gunzip > {REMOTE_DEADMAN} && "
            f"(nohup sh {REMOTE_DEADMAN} {int(deadline)} >/dev/null 2>&1 &)")


def deadman_check_command():
    return (f"cat {DEADMAN_LOG} 2>/dev/null; test -f {DEADMAN_PID} && "
            f"grep -qa deadman \"/proc/$(cat {DEADMAN_PID})/cmdline\" && echo {ARMED_MARK}")


def check_command(model):
    return (f"sh {REMOTE_CHECK_DIR}/instance_check.sh --gpu {model} --min-vram-mb {MIN_VRAM_MB} "
            f"--min-disk-gb {MIN_FREE_GB} --dir /workspace")


# --- the vast.ai CLI and SSH -------------------------------------------------

def key_configured():
    if os.environ.get("VAST_API_KEY"):
        return True
    config = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    paths = [os.path.join(config, name) for name in KEY_FILES] + [os.path.expanduser(LEGACY_KEY_FILE)]
    return any(os.path.isfile(path) for path in paths)


def vastai(*args, parse=True):
    argv = command("RPG_VASTAI", "vastai") + [str(a) for a in args] + ["--raw"]
    try:
        result = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120)
    except FileNotFoundError:
        raise SessionError("no `vastai` CLI: install it (pipx install vastai), see docs/ASSET_PIPELINE.md")
    except subprocess.TimeoutExpired:
        raise SessionError(f"`vastai {' '.join(map(str, args[:2]))}` timed out")
    if result.returncode != 0:
        raise SessionError(f"`vastai {' '.join(map(str, args[:2]))}` failed: "
                           f"{(result.stderr or result.stdout).strip()[:300]}")
    if parse:
        try:
            return json.loads(result.stdout)
        except ValueError:
            pass
    # stdin is /dev/null: a CLI that asks to confirm reads EOF, aborts and
    # still exits 0 (#157). Never take that for done. (Only on an answer that
    # is not JSON: an instance's status message may say anything.)
    said = result.stdout + result.stderr
    if any(mark in said for mark in REFUSED_MARKS):
        raise PromptRefused(f"`vastai {' '.join(map(str, args[:2]))}` asked for a confirmation and did nothing: "
                            f"{' '.join(said.split())[:300]}")
    if not parse:
        return result.stdout
    raise SessionError(f"`vastai {' '.join(map(str, args[:2]))}` gave no JSON: {result.stdout.strip()[:300]}")


def all_instances():
    instances = vastai("show", "instances")
    if isinstance(instances, dict) and "instances" in instances:
        instances = instances["instances"]
    # Anything but a list of instances is no proof that one is gone.
    if not isinstance(instances, list) or not all(isinstance(i, dict) and "id" in i for i in instances):
        raise SessionError(f"`vastai show instances` gave no list of instances: {json.dumps(instances)[:300]}")
    return instances


def labelled_instances():
    return [i for i in all_instances() if i.get("label") == LABEL]


def ssh_options(instance_id):
    return ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=accept-new",
            "-o", f"UserKnownHostsFile={os.path.join(state_dir(), f'known_hosts_{instance_id}')}",
            "-o", "ConnectTimeout=20", "-o", "ServerAliveInterval=30"]


def ssh(instance, remote, timeout=1800):
    argv = (command("RPG_SSH", "ssh") + ["-p", str(instance["port"])] + ssh_options(instance["id"])
            + [f"root@{instance['host']}", remote])
    try:
        result = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 124, ""
    return result.returncode, result.stdout + result.stderr


def scp(instance, files, remote_dir):
    argv = (command("RPG_SCP", "scp") + ["-P", str(instance["port"])] + ssh_options(instance["id"])
            + files + [f"root@{instance['host']}:{remote_dir}/"])
    return subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=300).returncode


# --- up ------------------------------------------------------------------------

def plan_lines(budget, hours, min_credit=MIN_CREDIT):
    cap = budget / hours
    deadline = time.time() + hours * 3600
    return cap, [
        f"budget: ${budget:.2f} over at most {hours:g} h; the dead-man deadline is the session's start + {hours:g} h",
        f"credit floor: the account's credit must be at least ${max(min_credit, budget):.2f} (the larger of "
        f"--min-credit ${min_credit:.2f} and the budget), or up rents nothing; top-up is the owner's call",
        f"price cap: ${cap:.3f}/h (budget / hours), for the GPU and its {DISK_GB} GB disk; and per offer, the "
        f"estimate (price x hours left, plus downloading {DOWNLOAD_GB} GB and uploading {UPLOAD_GB} GB at its "
        f"bandwidth prices) must fit what is left of the budget",
        f"search filters: GPU one of {', '.join(GPU_MODELS)} (compute capability 7.0-9.0; never a 50-series card), "
        f"1 GPU, reliability >= {MIN_RELIABILITY}, disk >= {DISK_GB} GB, download >= {MIN_INET_DOWN_MBPS} Mb/s, "
        f"verified host, rentable",
        f"search: vastai search offers '{search_query(cap)}' --storage {DISK_GB} -o dph_total --raw",
        "steps:",
        f"  0. read the credit (vastai show user --raw); refuse if it can't be read or is below "
        f"${max(min_credit, budget):.2f}",
        f"  1. refuse if an instance labelled {LABEL} is already there (status; down ends it)",
        "  2. search the offers; keep those on the GPU list whose estimate fits; take the cheapest",
        f"  3. rent it: vastai create instance OFFER --image {IMAGE} --disk {DISK_GB} --ssh --label {LABEL} "
        f"--onstart-cmd DEADMAN --cancel-unavail --raw",
        f"  4. wait until it runs (at most {RUN_TIMEOUT_S // 60} min) and answers on SSH; print its SSH host and port",
        f"  5. machine checks: copy instance_check.sh and memcheck.sh to {REMOTE_CHECK_DIR}/ and run: "
        f"{check_command('MODEL')} (the GPU is the one rented, >= {MIN_VRAM_MB} MB VRAM, compute capability "
        f"7.x-9.0, nvcc, >= {MIN_FREE_GB} GB free, the same 3 GB hashed 5 times alike)",
        f"  6. check the dead-man switch is armed: {deadman_check_command()}",
        f"  7. on a failed check: destroy it and go back to 2, at most {MAX_MACHINES} machines, within the budget",
        "  8. on any failure, an error here or Ctrl-C: destroy what it rented",
        f"destroying: vastai destroy instance ID -y --raw (up to {DESTROY_TRIES} times), until vastai show "
        f"instances no longer lists it (at most {DOWN_TIMEOUT_S // 60} min); if it still does, the command fails "
        "and says NOT DESTROYED",
        "dead-man switch: rented with this on-start command, which writes tools/asset_pipeline/deadman.sh to "
        f"{REMOTE_DEADMAN} and runs `sh {REMOTE_DEADMAN} DEADLINE` in the background; at DEADLINE it destroys the "
        "instance itself (DELETE https://console.vast.ai/api/v0/instances/$CONTAINER_ID/ with $CONTAINER_API_KEY), "
        f"logging to {DEADMAN_LOG}:",
        f"  {onstart_command(deadline)}",
        f"  (DEADLINE here: {int(deadline)}, {utc_text(deadline)}, as if started now)",
    ]


def wait_until_running(instance_id, deadline_s):
    last = None
    while True:
        info = vastai("show", "instance", instance_id)
        status = info.get("actual_status")
        if status != last:
            say(f"instance {instance_id}: {status or 'being provisioned'}"
                + (f" ({info['status_msg'].strip()[:120]})" if info.get("status_msg") else ""))
            last = status
        if status == "running" and info.get("ssh_host") and info.get("ssh_port"):
            return info
        if time.time() > deadline_s:
            raise SessionError(f"instance {instance_id} did not run within {RUN_TIMEOUT_S // 60} min")
        time.sleep(poll_s())


def wait_for(what, deadline_s, attempt):
    while True:
        ok, detail = attempt()
        if ok:
            return detail
        if time.time() > deadline_s:
            raise SessionError(f"{what}: {detail.strip()[-400:] if detail else 'no answer'}")
        time.sleep(poll_s())


def destroy(instance_id, why):
    say(f"destroying instance {instance_id}: {why}")
    if not destroy_and_confirm([instance_id]):
        say(f"instance {instance_id} is gone")
        return True
    return False


def still_listed(ids):
    """The ids vast.ai still lists; all of them when the list can't be read."""
    try:
        listed = {int(i["id"]) for i in all_instances()}
    except (SessionError, ValueError, TypeError) as e:
        say(f"  could not confirm: {e}")
        return set(ids)
    return set(ids) & listed


def destroy_and_confirm(ids):
    """Destroys the instances (vastai destroy instance ID -y) and waits until
    vast.ai no longer lists them, asking again up to DESTROY_TRIES times
    within the timeout. Returns the ids still listed: empty when all are
    gone. Every destroy goes through here (#157): up's on a failed check, on
    an error and on a signal, and down's."""
    ids = {int(i) for i in ids}
    left = set(ids)
    start = time.time()
    end = start + down_timeout_s()
    tries = 0
    refused = None
    while True:
        if tries < DESTROY_TRIES and time.time() >= start + tries * down_timeout_s() / DESTROY_TRIES:
            tries += 1
            for iid in sorted(left):
                try:
                    vastai("destroy", "instance", iid, "-y", parse=False)
                except PromptRefused as e:
                    refused = e
                    say(f"  {e}")
                except SessionError as e:
                    say(f"  destroy, try {tries} of {DESTROY_TRIES}: {e}")
        left = still_listed(left)
        # A CLI that prompts in spite of -y does so every time: no use waiting.
        if not left or refused is not None or time.time() > end:
            break
        time.sleep(poll_s())
    if left:
        listed = ", ".join(map(str, sorted(left)))
        say(f"ERROR: NOT DESTROYED: vast.ai still lists instance(s) {listed} after {tries} "
            f"tr{'y' if tries == 1 else 'ies'} to destroy them; they keep billing")
        if refused is not None:
            say("ERROR: the vastai CLI asked for a confirmation in spite of -y: check `vastai destroy instance "
                "--help` for the flag that skips it, and fix vast_session.py")
        say(f"ERROR: destroy them by hand now: `vastai destroy instance ID -y` for each of {listed}, then "
            f"`{PROG} status`, and check the vast.ai console")
    return left


def try_machine(instance_id, offer, model):
    """Waits for the instance, checks it and its dead-man switch. Returns
    (instance, None) or (None, why it failed)."""
    info = wait_until_running(instance_id, time.time() + RUN_TIMEOUT_S)
    instance = {"id": instance_id, "host": info["ssh_host"], "port": int(info["ssh_port"])}
    say(f"instance {instance_id} runs: ssh -p {instance['port']} root@{instance['host']}")
    state = load_state()
    state.update(host=instance["host"], port=instance["port"])
    save_state(state)

    def answers():
        code, out = ssh(instance, "true", timeout=60)
        return code == 0, out
    wait_for(f"instance {instance_id} does not answer on SSH", time.time() + SSH_TIMEOUT_S, answers)

    code, out = ssh(instance, f"mkdir -p {REMOTE_CHECK_DIR}", timeout=60)
    if code != 0 or scp(instance, CHECK_SCRIPTS, REMOTE_CHECK_DIR) != 0:
        return None, "could not copy the check scripts to it"
    say(f"checking the machine ({model}); the memory check takes a minute or two")
    code, out = ssh(instance, check_command(model))
    for line in out.strip().splitlines():
        say(f"  {line}")
    if code != 0:
        return None, "it failed the machine checks"

    def armed():
        code, out = ssh(instance, deadman_check_command(), timeout=60)
        if "NOT ARMED" in out:
            raise SessionError(f"the dead-man switch is not armed: {out.strip()[-300:]}")
        return code == 0 and ARMED_MARK in out and "armed:" in out, out
    try:
        out = wait_for("the dead-man switch is not armed", time.time() + ARM_TIMEOUT_S, armed)
    except SessionError as e:
        return None, str(e)
    for line in out.strip().splitlines():
        if ARMED_MARK not in line:
            say(f"  dead-man switch: {line}")
    return instance, None


def read_credit():
    """The account's credit in USD, or raises SessionError."""
    user = vastai("show", "user")
    try:
        return float(user["credit"])
    except (TypeError, KeyError, ValueError):
        raise SessionError(f"`vastai show user` gave no credit: {json.dumps(user)[:200]}")


def credit_refusal(budget, min_credit):
    """Why up must not rent on this account's credit, or None."""
    try:
        credit = read_credit()
    except SessionError as e:
        return (f"could not read the account's credit ({e}); up rents nothing without it. "
                "Ask the owner to check the account (User -> Read on the key is enough)")
    needed = max(min_credit, budget)
    if credit >= needed:
        say(f"credit: ${credit:.2f} (at least ${needed:.2f} needed)")
        return None
    why = (f"below the ${min_credit:.2f} floor" if credit < min_credit else
           f"below the session's ${budget:.2f} budget")
    return (f"the account's credit is ${credit:.2f}, {why}: ${needed:.2f} is needed. Ask the owner to top up "
            "the vast.ai account first (never top up yourself)")


def up(budget, hours, dry_run, min_credit=MIN_CREDIT):
    if budget is None or hours is None:
        missing = " and ".join(n for n, v in (("--budget USD", budget), ("--max-hours H", hours)) if v is None)
        say(f"up needs {missing}: the budget and the duration the owner approved for this session "
            "(CLAUDE.md, docs/ASSET_PIPELINE.md); nothing rented")
        return 2
    if budget <= 0 or hours <= 0:
        say("--budget and --max-hours must be more than 0; nothing rented")
        return 2
    if min_credit < 0:
        say("--min-credit can't be below 0; nothing rented")
        return 2
    cap, lines = plan_lines(budget, hours, min_credit)
    if dry_run:
        say("dry run: no vastai CLI or API key needed, nothing rented")
        for line in lines:
            print(line)
        say("dry run; nothing rented.")
        return 0
    if not key_configured():
        say("no vast.ai API key: put it in ~/.config/vastai/vast_api_key or $VAST_API_KEY "
            "(docs/ASSET_PIPELINE.md, \"The API key\"); nothing rented")
        return 1
    for line in lines[:4]:
        say(line)
    refusal = credit_refusal(budget, min_credit)
    if refusal:
        say(refusal + "; nothing rented")
        return 1

    start = time.time()
    deadline = start + hours * 3600
    spent = 0.0
    machines = 0
    rents = 0
    tried_machines = set()
    current = None  # the instance id rented and not yet handed over or destroyed
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, _on_signal)
    # In case the parent that started this blocked them.
    signal.pthread_sigmask(signal.SIG_UNBLOCK, {signal.SIGINT, signal.SIGTERM, signal.SIGHUP})
    try:
        existing = labelled_instances()
        if existing:
            ids = ", ".join(str(i.get("id")) for i in existing)
            say(f"an instance labelled {LABEL} is already there ({ids}): run `{PROG} status`, or `{PROG} down` "
                "to end it; nothing rented")
            return 1
        while machines < MAX_MACHINES and rents < MAX_RENTS:
            hours_left = (deadline - time.time()) / 3600
            if hours_left < MIN_HOURS_LEFT:
                say(f"only {hours_text(hours_left)} left before the deadline; nothing more rented")
                break
            offers = vastai("search", "offers", search_query(cap), "--storage", DISK_GB, "-o", "dph_total")
            fitting = []
            for offer in offers:
                model = gpu_model(offer.get("gpu_name"))
                if model is None or offer.get("machine_id") in tried_machines:
                    continue
                cost = estimate(offer, hours_left)
                if spent + cost <= budget:
                    fitting.append((cost, offer, model))
            say(f"{len(offers)} offers found, {len(fitting)} on the GPU list and within the "
                f"${budget - spent:.2f} left of the budget")
            if not fitting:
                say("no offer fits; nothing more rented (a bigger budget is the owner's call)")
                break
            cost, offer, model = min(fitting, key=lambda f: f[0])
            tried_machines.add(offer.get("machine_id"))
            say(f"renting {offer_text(offer)}; estimate ${cost:.2f} for the {hours_text(hours_left)} left")
            rents += 1
            try:
                created = vastai("create", "instance", offer["id"], "--image", IMAGE, "--disk", DISK_GB, "--ssh",
                                 "--label", LABEL, "--onstart-cmd", onstart_command(deadline), "--cancel-unavail")
            except SessionError as e:
                say(f"could not rent it: {e}")
                continue
            if not created.get("success") or not created.get("new_contract"):
                say(f"could not rent it: {json.dumps(created)[:300]}")
                continue
            current = int(created["new_contract"])
            rented_at = time.time()
            machines += 1
            save_state({"instance": current, "offer": offer.get("id"), "gpu": offer.get("gpu_name"),
                        "dph_total": price(offer), "budget": budget, "max_hours": hours,
                        "started": start, "deadline": deadline})
            say(f"rented instance {current} (machine {machines} of at most {MAX_MACHINES}); its dead-man switch "
                f"destroys it at {utc_text(deadline)}")
            try:
                instance, why = try_machine(current, offer, model)
            except SessionError as e:
                instance, why = None, str(e)
            if instance:
                state = load_state()
                state.update(instance=current, host=instance["host"], port=instance["port"])
                save_state(state)
                current = None
                say()
                say(f"ready: instance {instance['id']}, {offer.get('gpu_name')}, ${price(offer):.3f}/h")
                say(f"SSH host: {instance['host']}")
                say(f"SSH port: {instance['port']}")
                say(f"connect: ssh -p {instance['port']} root@{instance['host']}")
                say(f"the dead-man switch destroys it at {utc_text(deadline)} "
                    f"(in {hours_text((deadline - time.time()) / 3600)}); end it sooner with `{PROG} down`")
                return 0
            spent += (time.time() - rented_at) / 3600 * price(offer) + \
                float(offer.get("inet_down_cost") or 0) * FAILED_DOWNLOAD_GB
            if not destroy(current, why):
                return 1
            current = None
            clear_state()
        say(f"no fit machine within the budget, after {machines} machine(s); nothing left running")
        return 1
    except (Exception, Interrupted, KeyboardInterrupt) as e:
        what = "interrupted" if isinstance(e, (Interrupted, KeyboardInterrupt)) else f"error: {e}"
        say(what)
        # Nothing interrupts the destroying.
        for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(sig, signal.SIG_IGN)
        if current is not None:
            if destroy(current, f"up stopped ({what})"):
                clear_state()
        return 130 if isinstance(e, (Interrupted, KeyboardInterrupt)) else 1


# --- status and down -------------------------------------------------------------

def status(dry_run):
    if dry_run:
        say("dry run: would list the instances labelled " + LABEL + " (vastai show instances --raw), "
            "their state, time and cost so far, and the credit (vastai show user --raw)")
        return 0
    state = load_state()
    instances = labelled_instances()
    if not instances:
        say("no session instance is running" + (" (the state file names one: it is gone)" if state else ""))
    now = time.time()
    for inst in instances:
        iid = inst.get("id")
        started = float(inst.get("start_date") or now)
        up_hours = max(0.0, (now - started) / 3600)
        dph = float(inst.get("dph_total") or 0)
        say(f"instance {iid}: {inst.get('gpu_name')}, {inst.get('actual_status')}, ${dph:.3f}/h, "
            f"up {hours_text(up_hours)}, about ${dph * up_hours:.2f} so far (bandwidth not included)")
        if inst.get("ssh_host"):
            say(f"  ssh -p {inst.get('ssh_port')} root@{inst.get('ssh_host')}")
        if state.get("instance") == iid and state.get("deadline"):
            left = (state["deadline"] - now) / 3600
            say(f"  dead-man deadline {utc_text(state['deadline'])} "
                + (f"(in {hours_text(left)})" if left >= 0 else
                   f"(PASSED {hours_text(-left)} ago: the switch did not fire; run `{PROG} down`)")
                + f"; budget ${state.get('budget', 0):.2f}")
        if inst.get("actual_status") in ("stopped", "exited") or inst.get("intended_status") == "stopped":
            say(f"  WARNING: instance {iid} is stopped, and a stopped instance still bills its disk: "
                f"run `{PROG} down`")
    try:
        user = vastai("show", "user")
        if isinstance(user, dict) and "credit" in user:
            say(f"credit: ${float(user['credit']):.2f}")
    except SessionError:
        pass
    return 0


def down(dry_run):
    if dry_run:
        say(f"dry run: would destroy every instance labelled {LABEL}, and the one in {state_path()} "
            f"(vastai destroy instance ID -y --raw, up to {DESTROY_TRIES} times), then wait until vast.ai no "
            f"longer lists them (at most {DOWN_TIMEOUT_S // 60} min), and fail if it still does")
        return 0
    state = load_state()
    ids = {int(i["id"]) for i in labelled_instances()}
    if state.get("instance"):
        ids.add(int(state["instance"]))
    listed = {int(i.get("id", -1)) for i in all_instances()}
    ids &= listed
    if not ids:
        say("nothing to destroy: no session instance is running")
        clear_state()
        return 0
    say(f"destroying instance(s) {', '.join(map(str, sorted(ids)))}")
    if not destroy_and_confirm(ids):
        say(f"destroyed: {', '.join(map(str, sorted(ids)))}; vast.ai no longer lists them")
        clear_state()
        return 0
    return 1


def main(argv=None):
    parser = argparse.ArgumentParser(prog=PROG, description="Rent, check and destroy a vast.ai GPU instance "
                                     "within an approved budget (docs/ASSET_PIPELINE.md).")
    parser.add_argument("--dry-run", action="store_true", help="print the plan; no CLI, no key, nothing rented")
    sub = parser.add_subparsers(dest="command", required=True)
    up_parser = sub.add_parser("up", help="rent and check an instance")
    up_parser.add_argument("--budget", type=float, help="the session's budget in USD, as the owner approved it")
    up_parser.add_argument("--max-hours", type=float, help="the session's longest duration, as the owner approved it")
    up_parser.add_argument("--min-credit", type=float, default=MIN_CREDIT,
                           help=f"rent nothing when the credit is below this (default ${MIN_CREDIT:g}, never below 0) "
                           "or below the budget")
    for p in (up_parser, sub.add_parser("status", help="what's running and its cost so far"),
              sub.add_parser("down", help="destroy the session's instances and confirm")):
        p.add_argument("--dry-run", action="store_true", dest="sub_dry_run", help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    dry_run = args.dry_run or args.sub_dry_run
    if args.command == "up":
        return up(args.budget, args.max_hours, dry_run, args.min_credit)
    try:
        return status(dry_run) if args.command == "status" else down(dry_run)
    except SessionError as e:
        say(str(e))
        return 1


if __name__ == "__main__":
    sys.exit(main())
