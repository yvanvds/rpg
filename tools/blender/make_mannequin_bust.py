"""Makes the mannequin bust that tools/blender/cleanup_generated.py turns
hair and beards by (#96; see its BUST_REFERENCE): points on the bald
mannequin bust every image of the hair framing (hair_on_mannequin_3q) puts
the hair on, facing the front.

    tools/blender/run.sh tools/blender/make_mannequin_bust.py --raw <data>/queue_01/models/hair_buzz_cut_3.glb [--out FILE]

It takes them from a raw model of that framing with a short, symmetric
style (by default --out is tools/blender/mannequin_bust.json, which was
made from queue_01's hair_buzz_cut_3, a buzz cut that is the bust's own
shape). It imports the model as the cleanup does, undoes the framing's
view_pitch_deg, and turns it by its mirror plane (cleanup_generated.py's
mirror_turn(), turned within 45 degrees of facing the camera), which must be
clear. Then it takes SAMPLES points on its surface, drops those in the
bottom BELOW of its height (where the image cut the bust off across its
chest, and a cast shadow's plate can be: both vary from image to image),
keeps POINTS / 2 of the rest and adds their mirror images (so the bust is
symmetric, its mirror plane x = 0), with the whole model's centroid at the
origin and scaled so that it is 1 unit across its longest side (the
registration starts from the centroid and the size of the model it
registers to), and writes them with where they came from:

    {"source": <raw file name>, "source_sha256": …, "turned_deg": …,
     "mirror_fit": …, "below": BELOW, "points": [[x, y, z], …]}

It is a tool input, committed; the raw model isn't. Make it again only when
the framing's mannequin changes, then clean every hair and beard again.
"""

import argparse
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cleanup_generated as cleanup  # noqa: E402

PROG = "make_mannequin_bust.py"
FRAMING = "hair_on_mannequin_3q"
SAMPLES = 40000
BELOW = 0.3
POINTS = 2000
SEED = 0


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--raw", required=True, help="a raw model of the hair framing with a short, symmetric style")
    parser.add_argument("--out", default=cleanup.BUST_REFERENCE, help="default tools/blender/mannequin_bust.json")
    return parser.parse_args(argv)


def main():
    import bpy
    import numpy
    from mathutils import Matrix

    args = parse_args()
    framing = cleanup.batches.Config().framings[FRAMING]
    bpy.ops.wm.read_homefile(use_empty=True)
    raw = cleanup.import_raw(bpy, args.raw)
    pitch = Matrix.Rotation(math.radians(framing.get("view_pitch_deg", 0)), 3, "X")
    rng = numpy.random.default_rng(SEED)
    co = numpy.array(cleanup.surface_points(raw, SAMPLES, rng)) @ numpy.array(pitch).T
    snap, clear, fit = cleanup.mirror_turn(co @ cleanup.turn_matrix(cleanup.FACING_DEG).T)
    if not clear:
        sys.exit(f"{PROG}: {args.raw} has no clear mirror plane ({fit * 100:.2f}% of its size off): "
                 "make the bust from a short, symmetric style")
    yaw = cleanup.FACING_DEG + snap
    # Its mirror plane is now upright through its centroid, facing x.
    co = co @ cleanup.turn_matrix(yaw).T
    co -= co.mean(axis=0)
    size = (co.max(axis=0) - co.min(axis=0)).max()
    low, high = co[:, 2].min(), co[:, 2].max()
    co = co[co[:, 2] >= low + BELOW * (high - low)]
    co = co[rng.choice(len(co), POINTS // 2, replace=False)]
    co = numpy.concatenate([co, co * numpy.array([-1.0, 1.0, 1.0])])
    co /= size
    with open(args.out, "w") as f:
        f.write(json.dumps({"source": os.path.basename(args.raw), "source_sha256": cleanup.sha256(args.raw),
                            "turned_deg": round(yaw, 2), "mirror_fit": round(fit, 5), "below": BELOW},
                           indent="\t")[:-2])
        f.write(',\n\t"points": [\n')
        f.write(",\n".join(f"\t\t[{x:.5f}, {y:.5f}, {z:.5f}]" for x, y, z in co))
        f.write("\n\t]\n}\n")
    print(f"{PROG}: wrote {args.out}: {len(co)} points on {os.path.basename(args.raw)}'s bust, turned {yaw:.1f} deg "
          f"by its mirror plane ({fit * 100:.2f}% of its size off), without the bottom {BELOW * 100:g}% of its "
          "height")


if __name__ == "__main__":
    main()
