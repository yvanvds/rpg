#!/usr/bin/env python3
"""Makes the leaves and the barks of the trees (#407; docs/design/trees-and-foliage.md,
"Leaves and bark from scans"), and the leaves of bushes and ivy (#409), in assets/trees/textures/ out of CC0 scans.

    tools/generate_tree_scans.py                    # those that are missing or draft
    tools/generate_tree_scans.py --only oak_leaves  # one of them (repeatable)
    godot --headless --import

- <kind>_leaves: four different clusters of leaves, two by two, on the twig that they
  grow from: <kind>_leaves.webp, which the foliage shader cuts out, and
  <kind>_leaf_map.png, with a grey for each leaf. Every leaf is one of the scanned ones,
  eaten and torn as they are, that this bends, folds, turns and lights: no two are alike.
  A card of the generator shows one of the clusters. Those of a bush have its berries on them.
  A conifer has scanned sprays of needles instead of leaves, or, as the larch, tufts of needles that this draws (#411): a grey for each spray.
  The leaf map of a kind with glowing buds (#410) has three channels: the grey, and in the green how much a place glows.
- <kind>_bark: <kind>_bark_albedo.webp and <kind>_bark_normal.webp, a tile. In the alpha of the ember's: where it glows; and of the lantern oak's (#413): how deep a furrow is, in which its moss grows.

The scans (SCANS) are downloaded once, to the cache of tools/generate_grounds.py, and
checked against their SHA-256. How each kind is made is in LEAVES and BARKS.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest:
tools/blender/asset_manifest.py.
"""

import argparse
import io
import os
import sys
import zipfile

import numpy as np
from PIL import Image, ImageDraw

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_grounds as grounds  # noqa: E402

PROG = "generate_tree_scans.py"
OUT = "res://assets/trees/textures/"
CELL = 1024  # Pixels of one cluster, and
FINE = 2     # how many times finer it is drawn.
GREY = np.array([0.2126, 0.7152, 0.0722])

# The SHA-256 of each scan's zip (ambientcg.com/a/<scan>, by Lennart Demes) or files
# (polyhaven.com/a/<scan>). All are CC0, as their pages say (read on 2026-12-27).
SCANS = {
    "LeafSet016": "70993c9ff7a002ec78cab759fe153d37f2918463c3c320c3b963e524cee877b3",
    "LeafSet024": "5e750c97b02717b94284128704039563acdd40e3b01a2b4a852c08eff61f5621",
    "LeafSet015": "389ddb0f290d2d747f1f0a244f651631a37c5294b405816148fa76ed2bf9efb8",
    "LeafSet014": "8065d616032cc3a2dfa7ff40ba716e483b7fc854ae8c8f03fa95ada2cb7fccc6",
    "LeafSet004": "cb121b1e6d26022226a5d9c3c618f6d0322d487e43ba79eb13a106af9aadfb44",
    "LeafSet001": "26b43318e64ae442241f396309e78ee772dac53577bd92edc450d294b46ae9ba",
    "LeafSet017": "33a80b2ea270fa14db3b423c59cb339eb1d52b76e889d707d5f1bfa887650f4b",
    "Bark005": "8d48cc49ed3f1a655455ae2e746a8a1cfdd6447562d8127fd89f82acff527a96",
    "Bark003": "8a46c556a103194f314bd3e6414746fba7b65a7964cb99e47f8cc65360a9318d",
    "sakura_bark_diff_2k.jpg": "b01a0d6ffaca341e5e8806cac2b1594e5d28177be06767d31aa04c1536b8fffe",
    "sakura_bark_disp_2k.png": "1b7f4f49de7a8a4aec1e7cff4412214dd2e814b5d6876ca58acec735f91ae866",
    "sakura_bark_nor_gl_2k.jpg": "d14fb8263319f92a03749cd6e8c12696717c7745077a0f61f58357372f7fbfd8",
    "LeafSet013": "04ecfc83fc719dffda3620b47c0cc43b602efbc709106494612807df28501546",
    "LeafSet030": "76eac4cc672053d17c0f4c49deaaff096709af01528012a513ef890fe722962f",
    "LeafSet019": "3b2b26b9120fa29b495714f6f496ac6c51066cf0bd4bd453dd2bf587987480b5",
    "LeafSet002": "70e4803679df2f74803feb23be1f8777f0cc590cce64f5aeddbf4c9376a3a223",
    "Bark001": "bb7b274ed01fa4ec0a5df3d6ce6aa2bd613831f88fe6a747c54f7f3f9a92cc85",
    "rough_wood_diff_2k.jpg": "0bd2b3195db9b54d55aa0f842801220ec5e1d389f5fc1e670b378bdaca3f8e7b",
    "rough_wood_disp_2k.png": "11e031984e27ff58fa07b404e33ac9882b95f69b4686b7c8d352ff6f4bd4da2b",
    "rough_wood_nor_gl_2k.jpg": "b75cb1e989407e442c3255f3e05ea8c40162c0e5dc2efc9ef2515fce61319194",
    "Bark014": "2ae21b265b55512521b0c1f161ebaa5bbc9867d8e47327974027d38fb711d7eb",
    "pine_bark_diff_2k.jpg": "741f333ab9f8a0996d8a53905b5ac792fab77d7ccb8cac5fbaed8c99b9f6abd5",
    "pine_bark_disp_2k.png": "3cab0dd9efa1972168d6ad7245a5b561f7a700a039f9c1313d882b638d5d0925",
    "pine_bark_nor_gl_2k.jpg": "e91d024441a698523472ef2001be2eade2f73005d798466c7acd3ec5d585667f",
    "fir_tree_01_twig_diff_2k.jpg": "5504646d484a08649a9cd14402860063e69fd10072238f5afe72214e6bf478be",
    "fir_tree_01_twig_alpha_2k.png": "6eecd1cf1e059488be2a41d15bb3c8cb3d844765ed11be8087e6e02acd58b181",
    "pine_tree_01_twig_diff_2k.jpg": "288f8752514dfcfb78e5d6bc927b585605a13b050a1a79de78044f7c0574c0fc",
    "pine_tree_01_twig_alpha_2k.png": "1e5a1fe741f4cb731a3f537589db62a1cbcd380775e44d13f1b88b9e717df56b",
    "jolcham_oak_bark_01_diff_2k.jpg": "2eb8d1e79a64827ad70b20bc80bec2171494a442310099ac88d15970a46e6c5f",
    "jolcham_oak_bark_01_disp_2k.png": "86d7e46f20f9ed7cf71e7634b9af0d96123dfa86ae6b75edbaffaf34745c16bc",
    "jolcham_oak_bark_01_nor_gl_2k.jpg": "f0c17caeafb7aad681e7a376e754ed1593a6bf61acc0bc71a45d9850f29e2ae3",
    "bark_willow_02_diff_2k.jpg": "6bec05b58cad3907ba2704010f2d6878152b679e5f5ab5c6c6ff7d449c373a76",
    "bark_willow_02_disp_2k.png": "dab4417023bb94e9869a7465e766b796982b4419700d802ea6514c157871b4af",
    "bark_willow_02_nor_gl_2k.jpg": "53a852294a3cd51d55579615d33c73a6d439e380c375af627247b8ef39c38936",
    "fern_02_diff_2k.jpg": "9ee18172170728050871772e2cd6d8d37b52f9138e61b49b04486623f9caf84b",
    "fern_02_alpha_2k.png": "f51eb9b8f9f4b25a882f8fe12d1ef53ba69448bac7e71396ec1f05b684e9ea75",
}

# Where the single leaves are in a scan, stems down: the lines between them, down and across.
SHEETS = {
    "LeafSet016": ([0.32, 0.63], [0.5]),
    "LeafSet024": ([0.337, 0.663], [0.333, 0.662]),
    "LeafSet015": ([0.34, 0.628], [0.47]),
    "LeafSet014": ([0.33, 0.67], [0.512]),
    "LeafSet004": ([0.36, 0.63], [0.51]),
    "LeafSet001": ([0.32, 0.62], [0.5]),
    "LeafSet017": ([0.5], [0.345, 0.683]),
    "LeafSet013": ([0.155, 0.30, 0.458, 0.637, 0.815], []),
    "LeafSet030": ([0.25, 0.5, 0.76], [0.25, 0.505, 0.755]),
    "LeafSet019": ([0.375, 0.71], []),
    "LeafSet002": ([0.33, 0.67], [0.517]),
}
SKIP = {"LeafSet015": [3, 4, 5], "LeafSet013": [0]}  # Several leaves in one, or what is left of one.
# The twigs of Poly Haven's scanned conifers (#411): the box round each spray of needles, as shares of the picture (left, top, right, bottom),
# and how many quarters against the clock it has to be turned, for its stem to be below.
SPRAYS = {
    "fir_tree_01": [(0.19, 0.04, 0.43, 0.315, 0), (0.535, 0.09, 0.59, 0.23, 0), (0.65, 0.037, 0.937, 0.375, 0), (0.493, 0.255, 0.63, 0.402, 0),
                    (0.305, 0.40, 0.638, 0.78, 0), (0.638, 0.45, 0.955, 0.833, 0)],
    "pine_tree_01": [(0.03, 0.04, 0.217, 0.443, 0), (0.654, 0.335, 0.936, 0.522, 1)],
}
# The whole fronds of the scanned sword fern: the box round each, as above, and a place on it.
FRONDS = [((0.09, 0.11, 0.236, 0.74), (0.178, 0.5)), ((0.32, 0.025, 0.46, 0.72), (0.395, 0.5)), ((0.72, 0.11, 0.84, 0.76), (0.782, 0.4))]
SIDEWAYS = ["LeafSet030", "LeafSet019"]  # Their stems are to the right.

# "wide" is a leaf's width times that of its scan. "metres": how much a card shows, and
# "long": the length of a leaf with its stalk, both as on a card of that size. "shoots":
# how many side shoots the twig has, and "angle", how far they stand off. "apart": from
# leaf to leaf along a shoot; "bunch": how many are at its end. "droop", in degrees: how
# far a leaf bends to its tip, "fold": how far its halves are folded up. "color": of a
# leaf that takes no palette, from its darkest to its lightest. "leaflets": a leaf is so many
# of the scanned ones on one stalk, "in" so many pairs and one at the end; "leaflet": how long each is against
# the whole. "berries": how many bunches hang on a card, how many "each" has, how large one is ("radius", metres),
# and its colours; large ones are blackberries, unless they are "smooth", and so many metres "before" the twig they show between the leaves; those in "strings" hang below each other, the smallest at the end; those that "blush" are apples, red only on one side, and a "pear" has a neck. "whole": no leaf is cut off at the edge of the card. "tilt": how much the leaves are turned out of the
# picture, against those of the trees. "pairs_over": the share of its stalk that the pairs of leaflets are along. The "berries"
# of a kind with "glow" are buds or berries that glow. "blossoms": how many open flowers a card has, how large one is, the colours of its petals and of its heart.
# What hangs (#412) is drawn with its foot, from which it hangs, below, as any card has it, and is lit from the other side: "strands" are so many shoots
# that hang beside each other, with leaves "off" by so many degrees, or "threads" of moss, so many in each; "pods": how many bells hang on a card, how
# long and wide one is in metres, and its colours. A "frond" is one frond of a giant fern, on a square card, whose leaflets are each a scanned frond of a fern.
LEAVES = {
    "oak": dict(scans=["LeafSet016"], seed=11, metres=1.2, long=(0.085, 0.145), wide=1.0, shoots=11, angle=(30, 62),
                apart=0.034, bunch=6, droop=(-15, 75), fold=(0, 40), color=["#33451c", "#5f7a2e", "#93a34c"]),
    "beech": dict(scans=["LeafSet024", "LeafSet015"], seed=12, metres=1.2, long=(0.065, 0.11), wide=0.92, shoots=13, angle=(38, 60),
                  apart=0.028, bunch=2, droop=(-10, 45), fold=(0, 28), color=["#2f4a20", "#577c33", "#8ba653"]),
    "birch": dict(scans=["LeafSet004"], seed=13, metres=1.0, long=(0.055, 0.095), wide=1.05, shoots=14, angle=(28, 54),
                  apart=0.026, bunch=2, droop=(-10, 60), fold=(0, 40), color=["#3c5220", "#6b8636", "#a3b05a"]),
    "hazel": dict(scans=["LeafSet014"], seed=14, metres=1.1, long=(0.09, 0.155), wide=1.4, shoots=9, angle=(35, 65),
                  apart=0.045, bunch=2, droop=(-10, 60), fold=(0, 35), color=["#34491e", "#617c34", "#96a855"]),
    "bramble": dict(scans=["LeafSet001"], seed=15, whole=True, metres=1.0, long=(0.13, 0.19), wide=1.25, shoots=6, angle=(35, 70),
                    apart=0.052, bunch=2, droop=(-10, 40), fold=(0, 30), color=["#2f4a1e", "#54752f", "#8aa04a"], twig=[0.30, 0.13, 0.12],
                    leaflets=(1, 2), leaflet=0.55, berries=dict(bunches=9, each=(3, 6), radius=0.0095, spread=0.035, colors=["#17101c", "#1d1222", "#8c1626"])),
    "elder": dict(scans=["LeafSet001"], seed=16, whole=True, metres=1.15, long=(0.2, 0.29), wide=0.95, shoots=5, angle=(35, 65),
                  apart=0.07, bunch=2, droop=(0, 45), fold=(0, 25), color=["#35511f", "#5f8434", "#9ab356"],
                  leaflets=(2, 3), leaflet=0.42, berries=dict(bunches=6, each=(45, 70), radius=0.0048, spread=0.068, colors=["#120d1a", "#1c1428", "#3a1530"], stalk=[0.42, 0.08, 0.12])),
    "hawthorn": dict(scans=["LeafSet016"], seed=17, whole=True, metres=0.9, long=(0.04, 0.066), wide=1.15, shoots=14, angle=(35, 70),
                     apart=0.02, bunch=4, droop=(-10, 50), fold=(0, 40), color=["#2c451d", "#4d6e2b", "#83994a"],
                     berries=dict(bunches=26, each=(2, 5), radius=0.0068, spread=0.02, colors=["#a5130f", "#c4221a", "#7d0d10"])),
    "ivy": dict(scans=["LeafSet017"], seed=18, whole=True, metres=0.9, long=(0.055, 0.1), wide=1.0, shoots=10, angle=(25, 60),
                apart=0.034, bunch=2, droop=(0, 45), fold=(0, 14), color=["#1f3a1c", "#35592a", "#5f7f3c"]),
    "rowan": dict(scans=["LeafSet013"], seed=19, whole=True, metres=1.15, long=(0.15, 0.22), wide=2.5, shoots=8, angle=(32, 62),
                  apart=0.045, bunch=3, droop=(0, 55), fold=(0, 30), color=["#4a5f22", "#8f9430", "#d0a437"],
                  leaflets=(5, 7), leaflet=0.3, pairs_over=0.68,
                  berries=dict(bunches=24, each=(44, 70), radius=0.0115, spread=0.088, colors=["#f2321a", "#ff5230", "#d42214"], stalk=[0.36, 0.16, 0.10])),
    "ember": dict(scans=["LeafSet030"], seed=20, metres=1.15, long=(0.09, 0.16), wide=1.05, shoots=9, angle=(32, 66),
                  apart=0.040, bunch=4, droop=(0, 85), fold=(0, 45), color=["#4f1310", "#9c3216", "#d2702b"], twig=[0.075, 0.062, 0.06]),
    "emberwort": dict(scans=["LeafSet013"], seed=21, whole=True, metres=0.5, long=(0.055, 0.1), wide=2.6, shoots=5, angle=(16, 40),
                      apart=0.022, bunch=2, droop=(-10, 60), fold=(0, 30), color=["#1c2417", "#38331f", "#6b3a24"], twig=[0.17, 0.07, 0.05],
                      berries=dict(bunches=12, each=(4, 7), radius=0.009, spread=0.02, colors=["#ff8a2b", "#ffa347", "#f2661a"], glow=True)),
    "gorse": dict(scans=["LeafSet019"], seed=22, metres=0.8, long=(0.12, 0.2), wide=0.95, shoots=11, angle=(24, 52),
                  apart=0.036, bunch=3, droop=(-20, 25), fold=(0, 40), color=["#1f331a", "#38522a", "#5b7238"],
                  berries=dict(bunches=110, each=(6, 13), radius=0.0125, spread=0.036, colors=["#e8b414", "#f2c832", "#c98d10"])),
    "heather": dict(scans=["LeafSet002"], seed=23, metres=0.55, long=(0.05, 0.09), wide=0.8, shoots=16, angle=(12, 34),
                    apart=0.018, bunch=3, droop=(-15, 25), fold=(0, 40), color=["#2e3a22", "#4d5530", "#6f6a3e"], twig=[0.19, 0.12, 0.09],
                    berries=dict(bunches=150, each=(9, 16), radius=0.0036, spread=0.021, colors=["#8d4a8a", "#a765a0", "#6f3570"])),
    # The conifers (#411). A "leaf" of theirs is a whole spray of needles; "thicker" makes its needles so many pixels of the scan wider to each
    # side, for thinner ones are not there from some distance. Those of the larch are tufts that this draws.
    "fir": dict(scans=["fir_tree_01"], seed=24, whole=True, metres=1.5, long=(0.2, 0.36), wide=1.0, thicker=2, shoots=13, angle=(46, 64),
                apart=0.085, bunch=1, droop=(-8, 30), fold=(0, 14), tilt=0.45, color=["#1d3322", "#33522f", "#5c7a45"], twig=[0.17, 0.125, 0.09]),
    "pine": dict(scans=["pine_tree_01"], seed=25, whole=True, metres=1.2, long=(0.19, 0.3), wide=1.0, thicker=2, shoots=7, angle=(28, 56),
                 apart=0.075, bunch=5, droop=(-25, 20), fold=(0, 25), tilt=0.8, color=["#26381f", "#475f33", "#76874d"], twig=[0.19, 0.13, 0.09]),
    "larch": dict(scans=["tufts"], seed=26, metres=1.0, long=(0.05, 0.082), wide=1.0, shoots=17, angle=(30, 62),
                  apart=0.02, bunch=2, droop=(-20, 30), fold=(0, 30), tilt=0.9, color=["#7a5a1c", "#bd8f30", "#dcb75a"], twig=[0.20, 0.15, 0.10]),
    "juniper": dict(scans=["fir_tree_01"], seed=27, whole=True, metres=0.8, long=(0.075, 0.14), wide=1.05, thicker=3, shoots=13, angle=(18, 42),
                    apart=0.03, bunch=3, droop=(-15, 20), fold=(0, 40), tilt=0.9, color=["#26392c", "#46604a", "#7b9276"], twig=[0.17, 0.115, 0.08],
                    berries=dict(bunches=26, each=(3, 7), radius=0.0052, spread=0.026, colors=["#26314f", "#39496f", "#1b2238"])),
    # The Gloamwood (#412).
    "giant": dict(scans=["LeafSet024", "LeafSet015"], seed=28, metres=3.2, long=(0.20, 0.36), wide=0.9, shoots=13, angle=(34, 62),
                  apart=0.085, bunch=3, droop=(-10, 55), fold=(0, 32), color=["#143a35", "#23584a", "#4d8568"], twig=[0.16, 0.14, 0.12]),
    "duskleaf": dict(scans=["LeafSet004"], seed=29, metres=1.5, long=(0.10, 0.17), wide=1.0, shoots=11, angle=(32, 62),
                     apart=0.05, bunch=3, droop=(0, 70), fold=(0, 35), color=["#26356b", "#40549a", "#7b72b8"], twig=[0.15, 0.13, 0.16]),
    "alder": dict(scans=["LeafSet014"], seed=30, metres=1.1, long=(0.065, 0.115), wide=1.55, shoots=11, angle=(35, 64),
                  apart=0.036, bunch=2, droop=(-10, 50), fold=(0, 30), color=["#22401f", "#3f6530", "#6f8f4c"], twig=[0.14, 0.11, 0.09],
                  berries=dict(bunches=22, each=(2, 5), radius=0.0095, spread=0.03, colors=["#2a1c12", "#3a281a", "#4b3a22"])),
    "willow": dict(scans=["LeafSet013"], seed=31, metres=1.8, long=(0.09, 0.15), wide=1.25, strands=17, off=(12, 34),
                   apart=0.030, droop=(-10, 45), fold=(0, 25), color=["#3c5630", "#66824a", "#9bb07a"], twig=[0.30, 0.27, 0.12]),
    "bellwillow": dict(scans=["LeafSet013"], seed=32, metres=1.8, long=(0.09, 0.15), wide=1.25, strands=13, off=(12, 34),
                       apart=0.036, droop=(-10, 45), fold=(0, 25), color=["#35575a", "#5c8785", "#a0bdb6"], twig=[0.26, 0.24, 0.20],
                       pods=dict(count=13, long=(0.085, 0.135), wide=0.56, colors=["#a7a0cc", "#c4bcdf", "#9ab4d2"], glow=True)),
    "moss": dict(scans=[], seed=33, metres=1.6, strands=26, threads=24, color=["#46573f", "#6f8464", "#a5b48f"]),
    "vine": dict(scans=["LeafSet017"], seed=34, metres=2.2, long=(0.09, 0.17), wide=0.95, strands=6, off=(35, 80),
                 apart=0.085, droop=(10, 70), fold=(0, 20), color=["#1c3f30", "#2f6448", "#5d8c63"], twig=[0.17, 0.15, 0.10]),
    "giant_fern": dict(scans=["fern_02"], seed=35, metres=1.0, wide=1.35, droop=(-4, 30), fold=(0, 20), tilt=0.25, frond=True,
                       color=["#1f4a30", "#357049", "#79a566"], twig=[0.16, 0.20, 0.09]),
    # The open land (#416).
    "rose": dict(scans=["LeafSet001"], seed=36, whole=True, metres=0.9, long=(0.07, 0.11), wide=1.0, shoots=9, angle=(30, 66),
                 apart=0.034, bunch=2, droop=(-10, 45), fold=(0, 30), color=["#2f4d24", "#547a38", "#8fa95a"], twig=[0.30, 0.17, 0.11],
                 leaflets=(2, 3), leaflet=0.42,
                 blossoms=dict(count=15, radius=(0.028, 0.038), petals=["#e2588c", "#ee94b4", "#cf4479"], heart="#e8b93a")),
    "moonberry": dict(scans=["LeafSet015"], seed=37, whole=True, metres=0.9, long=(0.06, 0.1), wide=1.1, shoots=9, angle=(30, 62),
                      apart=0.036, bunch=2, droop=(-10, 45), fold=(0, 25), color=["#23424a", "#3f6a6c", "#86a8a0"], twig=[0.17, 0.15, 0.17],
                      berries=dict(bunches=30, each=(4, 8), radius=0.0115, spread=0.036, colors=["#dfe6f2", "#eef2f7", "#c5d3ea"], glow=True)),
    # The trees outside the forests (#414).
    "poplar": dict(scans=["LeafSet004"], seed=38, metres=1.2, long=(0.06, 0.1), wide=1.2, shoots=15, angle=(12, 27),
                   apart=0.027, bunch=2, droop=(-10, 50), fold=(0, 35), color=["#4a5a1e", "#8a8f30", "#cdb648"]),
    # Glossy, dark and round, on long stalks, with few pears, small and hard.
    "pear": dict(scans=["LeafSet004"], seed=45, metres=1.0, long=(0.06, 0.1), wide=0.92, shoots=12, angle=(26, 58), apart=0.032, bunch=5, droop=(0, 70), fold=(5, 45),
                 color=["#26391b", "#4a652b", "#8c9a4c"],
                 berries=dict(bunches=7, each=(1, 3), radius=0.021, spread=0.035, colors=["#8d8a3a", "#8a6a34"], smooth=True, pear=True, before=0.045)),
    "apple": dict(scans=["LeafSet015"], seed=39, metres=1.0, long=(0.06, 0.1), wide=1.3, shoots=11, angle=(34, 66),
                  apart=0.032, bunch=3, droop=(-10, 50), fold=(0, 40), color=["#34481f", "#5f7a30", "#a3a349"],
                  berries=dict(bunches=9, each=(1, 2), radius=0.032, spread=0.03, colors=["#9c1c17", "#ad2f1c", "#a9a03c"], smooth=True, blush=True, before=0.045)),
    "cherry": dict(scans=["LeafSet015"], seed=40, metres=1.1, long=(0.08, 0.135), wide=1.0, shoots=11, angle=(34, 64),
                   apart=0.036, bunch=3, droop=(0, 70), fold=(0, 35), color=["#8a3a20", "#c06a2a", "#dba244"], twig=[0.22, 0.13, 0.11],
                   berries=dict(bunches=24, each=(2, 4), radius=0.0135, spread=0.05, colors=["#8c0f18", "#b01820", "#5a0a14"], smooth=True, before=0.09)),
    "verdigris": dict(scans=["LeafSet014"], seed=41, metres=1.2, long=(0.07, 0.125), wide=1.15, shoots=10, angle=(32, 64),
                      apart=0.036, bunch=4, droop=(-15, 45), fold=(0, 40), color=["#2b5a4b", "#528c74", "#a3c6a6"], twig=[0.27, 0.18, 0.10]),
    "parasol": dict(scans=["LeafSet030"], seed=42, metres=1.3, long=(0.09, 0.15), wide=1.1, shoots=12, angle=(34, 66),
                    apart=0.032, bunch=4, droop=(-15, 40), fold=(0, 30), color=["#a34a5c", "#d27f8c", "#efb8b4"], twig=[0.17, 0.09, 0.10]),
    "osier": dict(scans=["LeafSet013"], seed=43, metres=1.4, long=(0.09, 0.145), wide=1.1, shoots=9, angle=(9, 22),
                  apart=0.026, bunch=2, droop=(-10, 40), fold=(0, 25), color=["#4d6236", "#7d9450", "#b6bf80"], twig=[0.42, 0.27, 0.09]),
    # The red berries that one picks (#333), as redcurrants: they hang in strings.
    "berry": dict(scans=["LeafSet014"], seed=44, whole=True, metres=0.75, long=(0.055, 0.1), wide=1.5, shoots=11, angle=(30, 66),
                  apart=0.03, bunch=3, droop=(-5, 60), fold=(0, 38), color=["#2e471d", "#54752f", "#8ca34f"], twig=[0.24, 0.17, 0.11],
                  berries=dict(bunches=13, each=(7, 13), radius=0.0088, spread=0.034, colors=["#c8160f", "#e0301c", "#8f0d12"], smooth=True, strings=True,
                               stalk=[0.36, 0.34, 0.12])),
}
TWIG = np.array([0.20, 0.155, 0.115])
LIGHT = np.array([-0.35, 0.72, 0.6]) / np.linalg.norm([-0.35, 0.72, 0.6])

# Each bark, and the scan that it is made of.
BARKS = {"beech": "Bark005", "birch": "sakura_bark", "hazel": "Bark003", "ember": "Bark001", "pale": "rough_wood", "fir": "Bark014", "pine": "pine_bark",
         "giant": "jolcham_oak_bark_01", "willow": "bark_willow_02", "duskleaf": "Bark005", "lantern": "jolcham_oak_bark_01",
         "cherry": "sakura_bark", "verdigris": "Bark003", "pear": "Bark001"}


# -- Scans ---------------------------------------------------------------------

def scan_file(scan, kind):
    """The picture of [kind] ("Color", ...) of an ambientCG scan, or the file [scan] of Poly Haven."""
    if scan.startswith("fern_02_"):
        return grounds.download(f"https://dl.polyhaven.org/file/ph-assets/Models/{scan.rsplit('.')[-1]}/2k/fern_02/{scan}", scan, SCANS[scan])
    if scan.split("_twig_")[0] in SPRAYS:
        url = f"https://dl.polyhaven.org/file/ph-assets/Models/{scan.rsplit('.')[-1]}/2k/{scan.split('_twig_')[0]}/{scan}"
        return grounds.download(url, scan, SCANS[scan])
    if "." in scan:
        name = next(name for name in BARKS.values() if scan.startswith(name + "_"))
        url = f"https://dl.polyhaven.org/file/ph-assets/Textures/{scan.rsplit('.')[-1]}/2k/{name}/{scan}"
        return grounds.download(url, scan, SCANS[scan])
    packed = grounds.download(f"{grounds.ZIP_URL}{scan}_2K-JPG.zip", f"{scan}_2K-JPG.zip", SCANS[scan])
    with zipfile.ZipFile(packed) as files:
        return io.BytesIO(files.read(f"{scan}_2K-JPG_{kind}.jpg"))


def picture(scan, kind=None):
    with Image.open(scan_file(scan, kind)) as image:
        values = np.asarray(image)
    values = values.astype(np.float32) / (65535.0 if values.dtype != np.uint8 else 255.0)
    return values if values.ndim == 3 else values[..., None]


def scanned_leaves(scan):
    """Every single leaf of a scan, upright: how light it is against its own mean, with its alpha."""
    color, alpha = picture(scan, "Color") ** 2.2, picture(scan, "Opacity")[..., :1]
    if scan in SIDEWAYS:
        color, alpha = np.rot90(color, -1), np.rot90(alpha, -1)
    side = alpha.shape[0]
    downs, acrosses = SHEETS[scan]
    out = []
    for y0, y1 in zip([0, *acrosses], [*acrosses, 1]):
        for x0, x1 in zip([0, *downs], [*downs, 1]):
            box = np.s_[int(y0 * side):int(y1 * side), int(x0 * side):int(x1 * side)]
            solid = alpha[box][..., 0] > 0.5
            # A speck of dust is no leaf: only rows and columns with more than that count.
            rows, columns = (np.flatnonzero(solid.sum(axis=k) > 3) for k in (1, 0))
            cut = np.s_[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]
            light = (color[box][cut] @ GREY.astype(np.float32))
            solid = solid[cut]
            light = np.where(solid, light / light[solid].mean(), 1.0)
            out.append(np.dstack([light, solid.astype(np.float32)]))
    return [leaf for i, leaf in enumerate(out) if i not in SKIP.get(scan, [])]


def _whole(solid):
    """What of [solid] hangs together with what is nearest to its middle: not the corner of what lies beside it in the scan."""
    rows, columns = np.nonzero(solid)
    nearest = np.argmin(np.hypot(rows - solid.shape[0] / 2, columns - solid.shape[1] / 2))
    found, count = np.zeros_like(solid), 0
    found[rows[nearest], columns[nearest]] = True
    while found.sum() > count:
        count = found.sum()
        for _ in range(8):
            for move, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
                found |= np.roll(found, move, axis) & solid
    return found


def needle_sprays(scan, thicker):
    """As scanned_leaves(), the sprays of needles of a scanned conifer, their needles [thicker] pixels wider to each side."""
    color, alpha = picture(f"{scan}_twig_diff_2k.jpg") ** 2.2, picture(f"{scan}_twig_alpha_2k.png")[..., 0] > 0.5
    side = alpha.shape[0]
    out = []
    for x0, y0, x1, y1, turns in SPRAYS[scan]:
        box = np.s_[int(y0 * side):int(y1 * side), int(x0 * side):int(x1 * side)]
        solid = np.pad(_whole(alpha[box]), thicker)
        light = np.pad(color[box] @ GREY.astype(np.float32), thicker)
        light = np.where(solid, light / light[solid].mean(), 0)
        for _ in range(thicker):
            # What has none takes that of the lightest of its neighbours.
            wider = np.max([np.roll(light, move, axis) for move, axis in ((0, 0), (1, 0), (-1, 0), (1, 1), (-1, 1))], axis=0)
            light = np.where(light > 0, light, wider)
        rows, columns = (np.flatnonzero((light > 0).sum(axis=k) > 3) for k in (1, 0))
        light = np.rot90(light[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1], turns)
        out.append(np.dstack([np.where(light > 0, light, 1.0), (light > 0).astype(np.float32)]))
    return out


def tufts():
    """As scanned_leaves(): the short, soft needles of a larch, some thirty from one bud, spread out from below the middle of the picture."""
    rng, side = np.random.default_rng(8), 200
    out = []
    for _ in range(6):
        light = np.zeros((side, side), np.float32)
        for angle in rng.permutation(np.linspace(-1.9, 1.9, 30)) + rng.normal(0, 0.06, 30):
            long, bend, own = side * rng.uniform(0.42, 0.62) * (1 - 0.13 * abs(angle)), rng.normal(0, 0.25), rng.uniform(0.7, 1.35)
            t = np.linspace(0.06, 1, 200)
            x, y = side / 2 + long * t * np.sin(angle + bend * t), side * 0.66 - long * t * np.cos(angle + bend * t)
            for across in np.arange(-3.0, 3.1, 0.7):
                here = np.abs(across) <= 3.0 * np.sqrt(1.02 - t)
                column = np.clip(x + across * np.cos(angle), 0, side - 1).astype(int)[here]
                row = np.clip(y + across * np.sin(angle), 0, side - 1).astype(int)[here]
                light[row, column] = (own * (0.62 + 0.5 * t) * (1.12 - 0.1 * abs(across)))[here]
        out.append(np.dstack([np.where(light > 0, light, 1.0), (light > 0).astype(np.float32)]))
    return out


def fern_fronds():
    """As scanned_leaves(), the whole fronds of the sword fern."""
    color, alpha = picture("fern_02_diff_2k.jpg")[..., :3] ** 2.2, picture("fern_02_alpha_2k.png")[..., 0] > 0.5
    side = alpha.shape[0]
    out = []
    for (x0, y0, x1, y1), (x, y) in FRONDS:
        box = np.s_[int(y0 * side):int(y1 * side), int(x0 * side):int(x1 * side)]
        piece = Image.fromarray((alpha[box] * 255).astype(np.uint8)).copy()
        ImageDraw.floodfill(piece, (int(x * side) - int(x0 * side), int(y * side) - int(y0 * side)), 128)
        solid = np.asarray(piece) == 128
        rows, columns = (np.flatnonzero(solid.any(axis=k)) for k in (1, 0))
        cut = np.s_[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]
        light, solid = (color[box] @ GREY.astype(np.float32))[cut], solid[cut]
        out.append(np.dstack([np.where(solid, light / light[solid].mean(), 1.0), solid.astype(np.float32)]))
    return out


# -- Leaves --------------------------------------------------------------------

def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


class Cluster:
    """One card's picture, seen from straight before it: x to the right, y up from the foot of the twig, z towards us."""

    def __init__(self, look, leaves, rng):
        self.look, self.leaves, self.rng = look, leaves, rng
        self.side = CELL * FINE
        self.scale = self.side / look["metres"]
        self.z = np.full(self.side * self.side, -9.0, np.float32)
        self.rgb = np.zeros((self.side * self.side, 3), np.float32)
        self.number = np.full(self.side * self.side, -1, np.int32)
        self.count = 0
        self.glowing = []  # The numbers of what glows.
        self.twig = np.array(look.get("twig", TWIG))
        # What hangs is upside down in the picture, and the light still comes from above.
        self.sun = LIGHT * [1, -1, 1] if "strands" in look else LIGHT

    def draw(self, points, colors):
        """Puts [points] in the picture, where nothing is before them."""
        x = np.floor((points[:, 0] / self.look["metres"] + 0.5) * self.side).astype(np.int64)
        y = np.floor((1.0 - points[:, 1] / self.look["metres"]) * self.side).astype(np.int64)
        seen = (x >= 8) & (x < self.side - 8) & (y >= 8) & (y < self.side)
        at, z, colors = (y * self.side + x)[seen], points[seen, 2].astype(np.float32), colors[seen]
        order = np.argsort(z, kind="stable")  # Of two at one place the last counts.
        at, z, colors = at[order], z[order], colors[order]
        before = z > self.z[at]
        self.z[at[before]] = z[before]
        self.rgb[at[before]] = colors[before]
        self.number[at[before]] = self.count

    def stem(self, path, thick, thin):
        """A twig along [path]."""
        steps = np.linalg.norm(np.diff(path, axis=0), axis=1)
        along = np.concatenate([[0], np.cumsum(steps)])
        t = np.linspace(0, along[-1], max(int(along[-1] * self.scale * 1.5), 2))
        middle = np.stack([np.interp(t, along, path[:, k]) for k in range(3)], axis=1)
        way = unit(np.gradient(middle, axis=0))
        side = unit(np.stack([-way[:, 1], way[:, 0], np.zeros(len(way))], axis=1))
        r = np.interp(t, [0, along[-1]], [thick, thin])
        r *= 1 + 0.18 * np.interp(t, np.arange(0, along[-1] + 0.02, 0.01), self.rng.normal(0, 1, len(np.arange(0, along[-1] + 0.02, 0.01))))
        for across in np.linspace(-1, 1, max(int(thick * 2 * self.scale * 1.6), 4)):
            normal = side * across + np.array([0, 0, 1.0]) * np.sqrt(max(1 - across ** 2, 0))
            points = middle + side * (r * across)[:, None] + np.array([0, 0, 1.0]) * (r * np.sqrt(max(1 - across ** 2, 0)))[:, None]
            light = 0.45 + 0.6 * np.clip(normal @ self.sun, 0, 1)
            self.draw(points, (self.twig ** 1.4 * 1.5)[None] * light[:, None])

    def leaf(self, base, way, long):
        """One of the scanned leaves, from [base] towards [way]."""
        rng, look = self.rng, self.look
        self.count += 1
        scan = self.leaves[rng.integers(len(self.leaves))]
        if rng.random() < 0.5:
            scan = scan[:, ::-1]
        high, wide = scan.shape[:2]
        rows = int(long * self.scale * 1.7)
        columns = max(int(rows * wide / high * look["wide"]), 8)
        v, u = np.mgrid[0:rows, 0:columns]
        v, u = (v + 0.5) / rows, (u + 0.5) / columns * 2 - 1
        half = long * wide / high * look["wide"] * 0.5
        # It bends to its tip, its halves fold up along the midrib, its edge waves, and it winds a little.
        bend = np.radians(rng.uniform(*look["droop"])) * v ** 1.2
        fold = np.radians(rng.uniform(*look["fold"])) * (0.7 + 0.5 * v)
        wave = 0.10 * np.sin(v * rng.uniform(7, 14) + np.sign(u) * rng.uniform(0, 3) + rng.uniform(0, 6)) * np.abs(u) ** 2
        curl = rng.normal(0, 0.22) * u ** 2
        wind = rng.normal(0, 0.55) * v
        step = long / rows
        ahead, under = np.cumsum(np.cos(bend), axis=0) * step, -np.cumsum(np.sin(bend), axis=0) * step
        a, b = u * half * np.cos(fold), np.abs(u) * half * np.sin(fold) + (wave + curl) * half
        a, b = a * np.cos(wind) - b * np.sin(wind), a * np.sin(wind) + b * np.cos(wind)
        ahead, under = ahead - b * np.sin(bend) * 0.0, under + b * np.cos(bend)
        # Most show their upper side, turned to the light; some have turned over.
        way = unit(way)
        normal = np.array([0.0, 0.25, 1.0]) + rng.normal(0, [0.55, 0.5, 0.25]) * look.get("tilt", 1.0)
        if rng.random() < 0.12:
            normal = -normal
        normal = unit(normal - way * (normal @ way))
        side = np.cross(way, normal)
        points = base + ahead[..., None] * way + a[..., None] * side + under[..., None] * normal

        across, along = np.gradient(points, axis=1), np.gradient(points, axis=0)
        faces = unit(np.cross(across, along))
        upper = np.sign((faces * np.array([0, 0, 1.0])).sum(-1))
        faces = faces * upper[..., None]
        light = 0.80 + 0.72 * np.clip(faces @ self.sun, 0, 1)
        # Its upper or its under side: the under side is paler and duller.
        under_side = (upper * np.sign((unit(np.cross(side, way)) @ normal)) < 0)[..., None]
        row = np.minimum(((1 - v) * high).astype(int), high - 1)
        column = np.minimum(((u + 1) / 2 * wide).astype(int), wide - 1)
        cloth = scan[row, column]
        veins = np.clip(cloth[..., 0], 0.25, 2.2) ** 1.35
        own = np.exp(rng.normal(0, 0.2))
        # Which of the kind's greens: a light one is yellower.
        dark, middle, pale = (np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in look["color"])
        t = np.clip(0.5 + rng.normal(0, 0.28), 0, 1)
        green = middle + (pale - middle) * max(2 * t - 1, 0) * 0.8 + (dark - middle) * max(1 - 2 * t, 0) * 0.6
        color = green * (own * veins * light)[..., None]
        color = np.where(under_side, color * 0.75 + 0.25 * (color @ GREY)[..., None] + 0.02, color)
        solid = cloth[..., 1] > 0.5
        self.draw(points[solid], color[solid])

    def compound(self, base, way, long):
        """A leaf of several leaflets: one at the end of the stalk, and pairs along it."""
        rng, look = self.rng, self.look
        way = unit(way + np.array([0, -0.15, 0]))
        side = unit(np.array([way[1], -way[0], rng.normal(0, 0.25)]))
        pairs = rng.integers(look["leaflets"][0], look["leaflets"][1] + 1)
        each = long * look["leaflet"]
        end = base + way * long * (1 - look["leaflet"])
        self.stem(np.array([base, (base + end) / 2 + rng.normal(0, 0.03, 3) * long, end]), 0.0016, 0.001)
        for pair in range(pairs):
            at = base + (end - base) * (1 - look.get("pairs_over", 0.42) * pair / max(pairs - 1, 1) - (0.22 if pairs > 1 else 0.12))
            for sided in (-1, 1):
                angle = np.radians(rng.normal(62, 8))
                self.leaf(at, way * np.cos(angle) + sided * side * np.sin(angle), each * rng.uniform(0.75, 1.0))
        self.leaf(end, way, each * rng.uniform(1.05, 1.25))

    def berries(self):
        """Its bunches of berries, before the leaves."""
        rng, look = self.rng, self.look["berries"]
        colors = [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in look["colors"]]
        # As many places on one as it has pixels.
        finer = max(look["radius"] * self.scale / 11.0, 1.0) * (1.6 if look.get("pear") else 1.0) if look.get("smooth") else 1
        theta, phi = np.meshgrid(np.linspace(0.02, np.pi / 2, int(22 * finer)), np.linspace(0, 2 * np.pi, int(60 * finer)))
        normal = np.stack([np.sin(theta) * np.cos(phi), np.sin(theta) * np.sin(phi), np.cos(theta)], axis=-1).reshape(-1, 3)
        light = 0.35 + 0.95 * np.clip(normal @ self.sun, 0, 1)
        shine = np.clip(normal @ unit(self.sun + [0, 0, 1.0]), 0, 1) ** 40 * 0.5
        twig = self.twig
        for place in rng.permutation(len(self.buds))[:look["bunches"]]:
            foot = self.buds[place][0]
            if abs(foot[0]) > 0.4 * self.look["metres"] or not 0.12 < foot[1] / self.look["metres"] < 0.9:
                continue
            self.twig = np.array(look.get("stalk", twig))
            middle = foot + np.array([rng.normal(0, 0.4), -0.9, 0.6]) * look["spread"]
            string = rng.normal(0, 0.28) if look.get("strings") else None
            for one in range(many := rng.integers(*look["each"])):
                away = rng.normal(0, 1, 3)
                away = away / np.linalg.norm(away) * rng.random() ** 0.4 * look["spread"] * [1.0, 0.6, 0.6]
                down = 0.0
                if string is not None:
                    down = (one + 1) / many
                    away = np.array([string * down, 0.9 - 2.6 * down, 0]) * look["spread"] + rng.normal(0, 0.75, 3) * look["radius"] * (1.2 - down)
                at = middle + away + [0, 0, 0.03 + look.get("before", 0.0)]
                self.count += 1
                self.stem(np.array([foot + [0, 0, 0.012], (foot + at) / 2 + [0, 0.1 * look["spread"], 0.01], at]), 0.0011, 0.0008)
                self.count += 1
                if look.get("glow"):
                    self.glowing.append(self.count)
                own = colors[min(int(rng.random() ** 2 * len(colors)), len(colors) - 1)] * rng.uniform(0.8, 1.25)
                r = look["radius"] * rng.uniform(0.8, 1.15) * (1.1 - 0.4 * down)
                # A blackberry is many small drops.
                bumps = 1 + (0.13 * np.sin(phi.ravel() * 6) * np.sin(theta.ravel() * 9) if r > 0.008 and not look.get("smooth") else 0)
                if look.get("blush"):
                    # An apple: red where the sun was, in streaks, and hollow round its stalk.
                    sunny = unit(rng.normal(0, 0.8, 3) + [0, 0.5, 0.5])
                    red = np.clip(0.55 + 0.75 * (normal @ sunny) + 0.12 * np.sin(np.arctan2(normal[:, 0], normal[:, 2]) * 23) + rng.normal(0, 0.25), 0, 1)[:, None]
                    own = (colors[-1] + (own - colors[-1]) * red) * rng.uniform(0.8, 1.05)
                    bumps = (1 - 0.34 * np.exp(-(1 - normal[:, 1]) / 0.05)) * (1 - 0.05 * np.abs(normal[:, 1]))
                shape = normal
                if look.get("pear"):
                    # Round below, and drawn out to its stalk above: a neck half as thick. Rust in specks, most of it round the stalk.
                    up = np.clip(normal[:, 1], 0, 1)
                    shape = normal * np.stack([1 - 0.42 * up ** 0.7, 1 + 0.75 * up, 1 - 0.42 * up ** 0.7], axis=1) - [0, 0.5, 0]
                    rust = np.clip(0.3 + 0.6 * up + 0.2 * np.sin(normal[:, 0] * 31 + 9 * normal[:, 1]) * np.sin(normal[:, 1] * 27 - 8 * normal[:, 0]), 0, 1)[:, None]
                    own = (colors[0] + (colors[-1] - colors[0]) * rust) * rng.uniform(0.85, 1.15)
                self.draw(at + shape * (r * np.reshape(bumps, (-1, 1))), own * np.reshape(light * bumps ** 3, (-1, 1)) + shine[:, None])
        self.twig = twig

    def blossoms(self):
        """Open flowers of five notched petals, before the leaves, that look towards us, each a little another way."""
        rng, look = self.rng, self.look["blossoms"]
        colors = [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in [*look["petals"], look["heart"]]]
        metres = self.look["metres"]
        done = []
        for place in rng.permutation(len(self.buds)):
            foot = self.buds[place][0]
            if len(done) >= look["count"]:
                break
            if abs(foot[0]) > 0.41 * metres or not 0.15 < foot[1] / metres < 0.92 or any(np.hypot(*(foot - other)[:2]) < 1.7 * look["radius"][1] for other in done):
                continue
            done.append(foot)
            r = rng.uniform(*look["radius"])
            way = unit(np.array([rng.normal(0, 0.45), rng.normal(0.25, 0.4), 1.0]))
            one = unit(np.cross(way, [0.1, 1.0, 0.0]))
            other = np.cross(way, one)
            middle = foot + np.array([0, 0, 0.06])
            t, turn = np.meshgrid(np.sqrt(np.linspace(0, 1, 60)), np.linspace(0, 2 * np.pi, 300))
            own = colors[min(int(rng.random() ** 1.5 * 3), 2)]
            spin = rng.uniform(0, 6)
            petal = np.abs(np.sin((turn - spin) * 2.5))  # 0 between two of them, 1 in the middle of one
            edge = 0.72 + 0.28 * petal ** 0.5 - 0.07 * np.exp(-((1 - petal) / 0.03) ** 2)
            cup = 0.34 * t ** 2 * r + 0.03 * r * np.sin(turn * 7 + spin) * t
            points = middle + (t * edge * r)[..., None] * (np.cos(turn)[..., None] * one + np.sin(turn)[..., None] * other) + cup[..., None] * way
            shade = (0.82 + 0.2 * petal * t) * (0.7 + 0.5 * max(way @ self.sun, 0))
            color = colors[1] + (own - colors[1]) * np.clip(1.5 * t - 0.4, 0, 1)[..., None]
            self.count += 1
            self.draw(points.reshape(-1, 3), (color * shade[..., None]).reshape(-1, 3))
            # Its stamens: a ring of gold drops.
            self.count += 1
            for _ in range(26):
                angle, far = rng.uniform(0, 2 * np.pi), r * rng.uniform(0.05, 0.3)
                drop = middle + far * (np.cos(angle) * one + np.sin(angle) * other) + 0.2 * r * way + rng.normal(0, 0.07 * r, (60, 3))
                self.draw(drop, np.repeat((colors[3] * rng.uniform(0.7, 1.15))[None], 60, axis=0))

    def shoot(self, base, way, long, thick, depth):
        """A shoot with leaves on both sides by turns, and [depth] orders of side shoots."""
        rng, look = self.rng, self.look
        steps = 14
        path = [np.asarray(base, float)]
        way = unit(np.asarray(way, float))
        for _ in range(steps):
            way = unit(way + rng.normal(0, 0.075, 3) + np.array([0, 0.012, 0]))
            path.append(path[-1] + way * long / steps)
        path = np.array(path)
        self.stems.append((path, thick, thick * 0.4))
        sided = 1 if rng.random() < 0.5 else -1

        def at(t):
            k = min(int(t * steps), steps - 1)
            return path[k] + (path[k + 1] - path[k]) * (t * steps - k), unit(path[k + 1] - path[k])

        def off(way, side, angle):
            """[way], turned to the [side] by [angle], and a little out of the picture."""
            turned = np.array([way[0] * np.cos(angle) + side * way[1] * np.sin(angle), way[1] * np.cos(angle) - side * way[0] * np.sin(angle), way[2]])
            return unit(turned + np.array([0, 0, rng.normal(0, 0.35)]))

        if depth > 0:
            number = look["shoots"] if depth == 2 else max(int(round(look["shoots"] * 0.45 * long / (look["metres"] * 0.45))), 1)
            for i in range(number):
                t = (0.03 if depth == 2 else 0.1) + 0.9 * (i + rng.uniform(0.1, 0.9)) / number
                place, along = at(t)
                # Shorter towards the end, so that the whole gets an uneven, rounded outline.
                reach = long * (0.66 if depth == 2 else 0.5) * (1.0 - 0.62 * t) * rng.uniform(0.65, 1.2)
                sided = -sided
                self.shoot(place, off(along, sided, np.radians(rng.uniform(*look["angle"]))), reach, thick * 0.55, depth - 1)
        start = 0.55 if depth == 2 else 0.2
        for i in range(int(long * (1 - start) / look["apart"])):
            place, along = at(min(start + (i + rng.uniform(0.2, 0.8)) * look["apart"] / long, 0.999))
            sided = -sided
            self.buds.append((place, off(along, sided, np.radians(rng.normal(52, 16)))))
        for i in range(look["bunch"]):
            place, along = at(0.985)
            self.buds.append((place, off(along, 1 if i % 2 else -1, np.radians(abs(rng.normal(12 + 24 * (i // 2), 10))))))

    def grow(self):
        rng, look = self.rng, self.look
        self.stems, self.buds = [], []
        self.shoot([0, 0, 0], [rng.normal(0, 0.12), 1, 0], look["metres"] * rng.uniform(0.74, 0.82), look["metres"] * 0.0065, 2)
        for stem in self.stems:
            self.stem(*stem)
        for place, way in self.buds:
            # In the picture, with its edges free.
            if rng.random() < 0.06 or abs(place[0]) > 0.43 * look["metres"] or place[1] > 0.93 * look["metres"]:
                continue
            tip = place + way * look["long"][1]
            if look.get("whole") and (abs(tip[0]) > 0.48 * look["metres"] or not 0.03 < tip[1] / look["metres"] < 0.98):
                continue
            (self.compound if "leaflets" in look else self.leaf)(place, way, rng.uniform(*look["long"]) * (0.7 if rng.random() < 0.18 else 1.0))
        if "berries" in look:
            self.berries()
        if "blossoms" in look:
            self.blossoms()
        return self.picture()

    def hang(self):
        """Strands that hang beside each other from the foot of the picture, with leaves or as threads of moss, and pods on them."""
        rng, look = self.rng, self.look
        metres = look["metres"]
        colors = [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in look["color"]]
        paths = []
        for strand in range(look["strands"]):
            far = 0.41 * metres * (2 * (strand + rng.uniform(0, 1)) / look["strands"] - 1)
            # The outer ones are shorter: the whole ends in a ragged point.
            long = metres * (0.97 - 0.42 * abs(far) / (0.41 * metres)) * rng.uniform(0.55, 1.0)
            t = np.linspace(0, 1, 26)
            wave = 0.012 * metres * (np.sin(t * rng.uniform(4, 8) + rng.uniform(0, 6)) + 0.6 * np.sin(t * rng.uniform(9, 15) + rng.uniform(0, 6))) * t
            paths.append(np.column_stack([far * (0.72 + 0.28 * np.clip(t * 3, 0, 1)) + wave, t * long, rng.normal(0, 0.03) + 0.02 * np.sin(t * 5 + strand)]))
        twig = self.twig
        for path in paths:
            if "threads" in look:
                # A lock of moss: threads that part and end at all heights.
                for _ in range(look["threads"]):
                    self.count += 1
                    pale = rng.uniform(0, 2)
                    own = colors[int(pale)] + (colors[min(int(pale) + 1, 2)] - colors[int(pale)]) * (pale % 1)
                    self.twig = (own * rng.uniform(0.75, 1.3) / 1.5) ** (1 / 1.4)
                    first = rng.integers(0, 12) if rng.random() < 0.55 else 0
                    last = max(int(len(path) * rng.uniform(0.35, 1.0)), first + 6)
                    piece = path[first:last].copy()
                    t = np.linspace(0, 1, len(piece))
                    piece[:, 0] += rng.normal(0, 0.012) * metres + t * rng.normal(0, 0.022) * metres + 0.011 * metres * np.sin(t * rng.uniform(9, 30) + rng.uniform(0, 6)) * np.sqrt(t)
                    piece[:, 2] += rng.normal(0, 0.03)
                    self.stem(piece, 0.0036 * metres / 1.6, 0.0014 * metres / 1.6)
                continue
            self.stem(path, 0.0032, 0.0013)
            along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
            sided, at = 1, rng.uniform(0.01, 0.05) * metres
            while at < along[-1]:
                place = np.array([np.interp(at, along, path[:, k]) for k in range(3)])
                ahead = unit(np.array([np.interp(min(at + 0.02, along[-1]), along, path[:, k]) for k in range(3)]) - place + [0, 1e-6, 0])
                angle = sided * np.radians(rng.uniform(*look["off"]))
                way = np.array([ahead[0] * np.cos(angle) + ahead[1] * np.sin(angle), ahead[1] * np.cos(angle) - ahead[0] * np.sin(angle), rng.normal(0, 0.25)])
                tip = place + way * look["long"][1]
                if abs(tip[0]) < 0.485 * metres and tip[1] < 0.985 * metres:
                    self.leaf(place, way, rng.uniform(*look["long"]) * (1 - 0.35 * at / along[-1]))
                sided = -sided
                at += look["apart"] * rng.uniform(0.7, 1.3)
        if "pods" in look:
            self.pods(paths)
        self.twig = twig
        return self.picture()

    def pods(self, paths):
        """Bells that hang from the strands on stalks of their own: ribbed, and open below."""
        rng, look = self.rng, self.look["pods"]
        colors = [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in look["colors"]]
        t, turn = np.meshgrid(np.linspace(0, 1, 260), np.linspace(0, np.pi, 260))
        wide = np.sqrt(np.clip(1 - (1 - t) ** 2.4, 0, 1)) * (0.74 + 0.30 * t ** 3) * (1 + 0.05 * np.cos(turn * 12))
        for _ in range(look["count"]):
            path = paths[rng.integers(len(paths))]
            k = rng.integers(6, len(path))
            long = rng.uniform(*look["long"])
            foot = path[k] + [rng.normal(0, 0.02), 0, 0.05]
            top = foot + [rng.normal(0, 0.012), rng.uniform(0.03, 0.07), 0.015]
            if top[1] + long > 0.98 * self.look["metres"] or abs(top[0]) > 0.45 * self.look["metres"]:
                continue
            self.count += 1
            self.stem(np.array([path[k], foot, top]), 0.0016, 0.0012)
            self.count += 1
            if look.get("glow"):
                self.glowing.append(self.count)
            lean = rng.normal(0, 0.15)
            r = 0.5 * look["wide"] * long * wide
            points = np.stack([top[0] + r * np.cos(turn) + lean * long * t, top[1] + long * t, top[2] + r * np.sin(turn)], axis=-1)
            normal = np.stack([np.cos(turn), -0.4 * (1 - t), np.sin(turn)], axis=-1)
            ribs = 0.86 + 0.22 * np.cos(turn * 12)
            light = (0.55 + 0.6 * np.clip(normal @ self.sun, 0, 1)) * ribs * (0.7 + 0.5 * t)
            own = colors[rng.integers(len(colors))] * rng.uniform(0.85, 1.2)
            self.draw(points.reshape(-1, 3), (own * light[..., None]).reshape(-1, 3))

    def frond(self):
        """One frond of a giant fern, from the foot of the picture to its top."""
        rng = self.rng
        t = np.linspace(0, 1, 40)
        path = np.column_stack([0.012 * np.sin(t * 3 + rng.uniform(0, 6)), t * 0.985, np.zeros(40)])
        self.stem(path, 0.0075, 0.0012)
        at, sided = 0.09, 1
        while at < 0.98:
            # Longest a third up, short at the foot, and a point at the end.
            long = 0.225 * np.clip((at - 0.02) / 0.25, 0.25, 1) ** 0.7 * np.clip((1.0 - at) / 0.66, 0, 1) ** 0.75 * rng.uniform(0.88, 1.08)
            rise = np.radians(rng.normal(16 + 26 * at, 4.0))
            if long > 0.012 and rng.random() > 0.03:
                self.leaf(np.array([np.interp(at, path[:, 1], path[:, 0]), at, 0.0]), np.array([sided * np.cos(rise), np.sin(rise), 0.0]), long)
            sided = -sided
            at += 0.0150 * (1.25 - 0.6 * at)
        return self.picture()

    def picture(self):
        """(the colours, the alpha, which leaf each place is on), half as large."""
        side, scale = self.side, self.scale
        z = self.z.reshape(side, side)
        there = z > -8
        shade = np.ones((side, side), np.float32)
        # What lies before a place in the way of the light shades it, softer from further off.
        for k in range(1, 13):
            far = 0.006 * k
            dx, dy = int(round(self.sun[0] * far * scale)), int(round(-self.sun[1] * far * scale))
            before = np.roll(z, (-dy, -dx), (0, 1))
            shade -= 0.052 * np.clip((before - z - self.sun[2] * far) / 0.008, 0, 1) * there
        # And so does what lies before it all round.
        step = 8
        low = np.where(there, z, -0.12).reshape(side // step, step, side // step, step).mean(axis=(1, 3))
        for sigma in (3, 9):
            low_soft = soft(low, sigma)
            around = np.asarray(Image.fromarray(low_soft).resize((side, side), Image.BILINEAR))
            shade *= 1 - 0.55 * np.clip((around - z) / 0.09, 0, 0.8)
        rgb = self.rgb.reshape(side, side, 3) * shade[..., None]

        def smaller(values):
            return values.reshape(CELL, FINE, CELL, FINE, -1).mean(axis=(1, 3))

        alpha = smaller(there[..., None].astype(np.float32))
        rgb = smaller(rgb * there[..., None]) / np.maximum(alpha, 1e-6)
        return rgb, alpha[..., 0], self.number.reshape(side, side)[::FINE * 2, ::FINE * 2]


def soft(values, sigma):
    """[values] blurred, their edges going on."""
    reach = int(3 * sigma)
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) / sigma) ** 2)
    kernel /= kernel.sum()
    for axis in (0, 1):
        wide = np.pad(values, [(reach, reach) if k == axis else (0, 0) for k in (0, 1)], mode="edge")
        values = np.apply_along_axis(lambda line: np.convolve(line, kernel, "valid"), axis, wide)
    return values.astype(np.float32)


def filled(values, known):
    """[values] with what is not [known] taken from the nearest that is."""
    values, known = values.copy(), known.copy()
    while not known.all():
        for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1)):
            from_there = np.roll(known, shift, axis) & ~known
            values[from_there] = np.roll(values, shift, axis)[from_there]
            known |= from_there
    return values


def make_leaves(kind):
    look = LEAVES[kind]
    leaves = []
    for scan in look["scans"]:
        leaves += needle_sprays(scan, look["thicker"]) if scan in SPRAYS else tufts() if scan == "tufts" else fern_fronds() if scan == "fern_02" else scanned_leaves(scan)
    sheet = np.zeros((2 * CELL, 2 * CELL, 4), np.float32)
    leaf_map, glows = np.zeros((CELL, CELL), np.float32), np.zeros((CELL, CELL), np.float32)
    for cell in range(4):
        cluster = Cluster(look, leaves, np.random.default_rng([look["seed"], cell]))
        rgb, alpha, number = cluster.hang() if "strands" in look else cluster.frond() if "frond" in look else cluster.grow()
        solid = alpha > 0.5
        print(f"{PROG}: {kind}, cluster {cell}: {cluster.count} leaves over {solid.mean():.0%} of the card", flush=True)
        rgb = np.where(solid[..., None], rgb, (rgb[solid].mean(axis=0)))
        here = np.s_[cell // 2 * CELL:(cell // 2 + 1) * CELL, cell % 2 * CELL:(cell % 2 + 1) * CELL]
        sheet[here] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), alpha])
        # Leaves that touch have greys far apart: they grew one after the other.
        greys = (np.arange(cluster.count + 1) * 0.6180339887) % 1.0
        half = np.s_[cell // 2 * CELL // 2:(cell // 2 + 1) * CELL // 2, cell % 2 * CELL // 2:(cell % 2 + 1) * CELL // 2]
        number = filled(number, number >= 0)
        leaf_map[half] = greys[number]
        glows[half] = np.isin(number, cluster.glowing)
    picture_file, map_file = files(f"{kind}_leaves")
    save(sheet, picture_file, quality=90, alpha_quality=100)
    if look.get("berries", look.get("pods", {})).get("glow"):
        save(np.dstack([leaf_map, glows, np.zeros_like(glows)]), map_file, optimize=True)
    else:
        Image.fromarray(np.rint(leaf_map * 255).astype(np.uint8), "L").save(asset_manifest.abs_path(map_file), optimize=True)
    write_import(picture_file, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.5})
    write_import(map_file, {})
    lit = sheet[sheet[..., 3] > 0.5][:, :3]
    lit = np.where(lit <= 0.04045, lit / 12.92, ((lit + 0.055) / 1.055) ** 2.4) @ GREY
    print(f"{PROG}: {kind}_leaves: leaf_light {lit.mean():.3f}; its light goes from {np.percentile(lit, 2) / lit.mean():.2f} "
          f"to {np.percentile(lit, 98) / lit.mean():.2f} times that", flush=True)


# -- Bark ----------------------------------------------------------------------

def square(values):
    """A tile of SIDE by SIDE pixels, of one that may be twice as wide as high, or twice as high as wide."""
    if values.shape[0] == 2 * values.shape[1]:
        return square(values.transpose(1, 0, 2)).transpose(1, 0, 2)
    if values.shape[1] == 2 * values.shape[0]:
        # Twice over each other; the second time moved aside, so that the marks don't stand in a line.
        aside = np.roll(values, values.shape[1] * 2 // 5, axis=1)
        values, aside = np.concatenate([values, values]), np.concatenate([aside, aside])
        share = np.clip(0.5 - 1.6 * np.cos(np.arange(len(values)) / len(values) * 2 * np.pi), 0, 1)
        values = values + (aside - values) * share[:, None, None]
    every = values.shape[0] // grounds.SIDE
    return values.reshape(grounds.SIDE, every, grounds.SIDE, every, -1).mean(axis=(1, 3))


def make_bark(kind):
    blurred, spread_out, ramp = grounds.blurred, grounds.spread_out, grounds.ramp
    hexes = lambda *colors: [[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in colors]
    scan = BARKS[kind]
    if scan[0].isupper():
        color, height, normal = (square(picture(scan, k)) for k in ("Color", "Displacement", "NormalGL"))
    else:
        color, height, normal = (square(picture(f"{scan}_{k}_2k.{e}")) for k, e in (("diff", "jpg"), ("disp", "png"), ("nor_gl", "jpg")))
    light, height = color[..., :3].mean(axis=-1), height[..., 0]
    normal = normal[..., :3] * 2 - 1
    strength, glow = 1.0, None
    if kind == "beech":
        # Smooth and silver grey, with paler and greener clouds, and the scars of old branches dark.
        fine = light - blurred(light, 24)
        cloud = blurred(light, 24)
        cloud = spread_out(cloud - blurred(cloud, 260))
        t = np.clip(0.5 + 0.30 * (cloud - 0.5) + 3.2 * fine, 0, 1)
        painted = ramp(hexes("#443f37", "#7f776a", "#a89f8e", "#c6bda9"), t)
        green = spread_out(blurred(color[..., 1] - color[..., 2], 30))
        painted *= 1 - 0.06 * green[..., None] * np.array([0.8, 0.2, 1.4])
        strength = 0.8
    elif kind == "birch":
        # White, in thin peeling layers with short dark lines across; rough black patches where it has burst.
        rough = np.abs(height - blurred(height, 7))
        burst = blurred(rough, 5)
        burst = spread_out(burst, 60, 99.4)
        fine = light - blurred(light, 10)
        # With a torn edge.
        burst = np.clip((burst + 3.0 * fine + 9.0 * (height - blurred(height, 4)) - 0.42) / 0.16, 0, 1) * np.clip(burst * 3, 0, 1)
        lines = spread_out(blurred(np.maximum(fine, 0), 1.0), 86, 99.5) * (1 - np.clip(burst * 3, 0, 1))
        paper = spread_out(blurred(light, 60) - blurred(light, 250))
        rng = np.random.default_rng(3)
        y, x = np.mgrid[0:grounds.SIDE, 0:grounds.SIDE] / grounds.SIDE
        marks = np.zeros_like(light)
        for _ in range(26):
            cx, cy, wide, tall = rng.random(), rng.random(), rng.uniform(0.03, 0.13), rng.uniform(0.002, 0.007)
            dx, dy = (x - cx + 0.5) % 1 - 0.5, (y - cy + 0.5 + 0.012 * np.sin(x * 2 * np.pi * 2 + cx * 9)) % 1 - 0.5
            marks = np.maximum(marks, np.clip(1.3 - (dx / wide) ** 2 - (dy / tall) ** 2 + 3 * fine, 0, 1))
        t = np.clip(0.80 + 0.22 * (paper - 0.5) + 1.2 * np.minimum(fine, 0.02), 0, 1)
        painted = ramp(hexes("#8d8578", "#b9b1a3", "#dcd6ca", "#eeeae0"), t)
        dark = np.clip(np.maximum(np.maximum(burst, 0.62 * lines), 0.85 * marks), 0, 1)[..., None]
        painted = painted * (1 - dark) + np.array([0.115, 0.10, 0.092]) * (0.75 + 2.5 * np.clip(fine, -0.1, 0.2))[..., None] * dark
        strength = 1.0
    elif kind == "ember":
        # Black as coal, with a little ash on its plates; deep in its cracks it glows, in some places more than in others.
        fine = light - blurred(light, 24)
        ash = spread_out(blurred(light, 9) - blurred(light, 120), 20, 99.5)
        painted = ramp(hexes("#0b0908", "#1c1817", "#332e2c", "#5c5551"), np.clip(0.34 + 0.22 * (ash - 0.5) + 1.5 * fine, 0, 1))
        deep = blurred(np.clip((0.36 - spread_out(height)) / 0.3, 0, 1), 1.6)
        rng = np.random.default_rng(6)
        clouds = spread_out(blurred(rng.normal(0, 1, light.shape).astype(np.float32), 55))
        glow = np.clip(deep * 1.25, 0, 1) ** 1.3 * np.clip(0.18 + 1.5 * (clouds - 0.28), 0.12, 1)
        # What glows deep in it shines a little on the walls of the crack.
        glow = np.maximum(glow, 0.34 * np.clip(blurred(glow, 5) * 1.8, 0, 1))
        strength = 1.3
    elif kind == "pale":
        # Bare wood that has gone white as a bone: smooth, with a fine grain, and long dark splits.
        fine = light - blurred(light, 16)
        cloud = spread_out(blurred(light, 16) - blurred(light, 200))
        split = np.clip((blurred(light, 60) - light - 0.075) / 0.10, 0, 1)[..., None]
        painted = ramp(hexes("#a39a89", "#cfc7b6", "#e6e0d2", "#f4f0e6"), np.clip(0.60 + 0.30 * (cloud - 0.5) + 2.0 * fine, 0, 1))
        painted = painted * (1 - split) + np.array([0.16, 0.135, 0.11]) * split
        strength = 1.1
    elif kind in ("fir", "pine"):
        # Scales with the scan's own colours, duller on the fir, and dark between them.
        own = color[..., :3] - light[..., None]
        fine = light - blurred(light, 20)
        cloud = spread_out(blurred(light, 20) - blurred(light, 220))
        ramped = hexes("#2b2520", "#5a4d43", "#83766a", "#a59a8d") if kind == "fir" else hexes("#2a1f19", "#5f4636", "#8d6c56", "#b0937c")
        painted = ramp(ramped, np.clip(0.5 + 0.25 * (cloud - 0.5) + 2.0 * fine, 0, 1)) + own * (0.35 if kind == "fir" else 0.75)
        painted *= 1 - 0.35 * np.clip((0.42 - spread_out(height)) / 0.42, 0, 1)[..., None]
        strength = 1.2
    elif kind in ("giant", "willow"):
        # Of the giants: dark and cool, with the moss and the lichen that grow on the scanned tree; of the willow: grey, with its long ridges.
        own = color[..., :3] - light[..., None]
        fine = light - blurred(light, 24)
        cloud = spread_out(blurred(light, 24) - blurred(light, 260))
        ramped = hexes("#1e1f1c", "#444640", "#6d7166", "#9ba192") if kind == "giant" else hexes("#2a2520", "#5a5145", "#867b6a", "#b0a692")
        painted = ramp(ramped, np.clip(0.42 + 0.35 * (cloud - 0.5) + 1.9 * fine, 0, 1)) + own * (0.6 if kind == "giant" else 0.3)
        painted *= 1 - 0.4 * np.clip((0.4 - spread_out(height)) / 0.4, 0, 1)[..., None]
        strength = 1.3
    elif kind == "lantern":
        # Old oak: warm grey ridges, and between them furrows that go nearly black, for the moss in them to stand out.
        own = color[..., :3] - light[..., None]
        fine = light - blurred(light, 24)
        cloud = spread_out(blurred(light, 24) - blurred(light, 260))
        painted = ramp(hexes("#231c15", "#57493a", "#877560", "#b09d84"), np.clip(0.46 + 0.3 * (cloud - 0.5) + 2.0 * fine, 0, 1)) + own * 0.25
        # A ridge is one against what lies round it, or the moss would lie in pools instead of in lines.
        deep = np.clip((0.56 - spread_out(height - 0.7 * blurred(height, 90))) / 0.4, 0, 1)
        painted *= 1 - 0.45 * deep[..., None]
        glow = np.clip(blurred(deep, 1.2), 0, 1)
        strength = 1.4
    elif kind == "cherry":
        # Red-brown with a silver shine, in bands that peel, and rough pale lines across.
        fine = light - blurred(light, 14)
        cloud = spread_out(blurred(light, 14) - blurred(light, 200))
        painted = ramp(hexes("#2b1713", "#5c342b", "#875a4a", "#b39482"), np.clip(0.42 + 0.34 * (cloud - 0.5) + 2.6 * fine, 0, 1))
        strength = 1.1
    elif kind == "pear":
        # Cracked deep into small square blocks: dark and cool grey, paler on the blocks, with a little brown in it and nearly black between them.
        own = color[..., :3] - light[..., None]
        fine = light - blurred(light, 24)
        cloud = spread_out(blurred(light, 24) - blurred(light, 240))
        painted = ramp(hexes("#1b1715", "#463e38", "#766b60", "#a59a8b"), np.clip(0.44 + 0.28 * (cloud - 0.5) + 1.7 * fine, 0, 1)) + own * 0.3
        painted *= 1 - 0.5 * np.clip((0.42 - spread_out(height)) / 0.42, 0, 1)[..., None]
        strength = 1.4
    elif kind == "verdigris":
        # Copper: brown and dark where the weather does not come, in its cracks, and over the rest the green that copper gets, in runs and clouds.
        fine = light - blurred(light, 26)
        rng = np.random.default_rng(14)
        clouds = spread_out(blurred(rng.normal(0, 1, light.shape).astype(np.float32), 38))
        high = spread_out(height - 0.6 * blurred(height, 70))
        green = np.clip((0.75 * clouds + 0.75 * high - 0.56) / 0.3, 0, 1)[..., None]
        copper = ramp(hexes("#1d100b", "#5a2e1b", "#96532f", "#c98754"), np.clip(0.45 + 2.6 * fine + 0.2 * (high - 0.5), 0, 1))
        patina = ramp(hexes("#23463b", "#46796a", "#75a591", "#b3d3bd"), np.clip(0.46 + 0.3 * (clouds - 0.5) + 2.8 * fine, 0, 1))
        painted = copper * (1 - green) + patina * green
        strength = 1.1
    elif kind == "duskleaf":
        # Smooth, and the grey of slate, with paler clouds.
        fine = light - blurred(light, 24)
        cloud = blurred(light, 24)
        cloud = spread_out(cloud - blurred(cloud, 260))
        painted = ramp(hexes("#26252c", "#4a4853", "#6f6d79", "#9a98a2"), np.clip(0.45 + 0.34 * (cloud - 0.5) + 3.4 * fine, 0, 1))
        strength = 0.9
    else:
        fine = light - blurred(light, 30)
        cloud = spread_out(blurred(light, 30) - blurred(light, 220))
        painted = ramp(hexes("#3a2f26", "#6b5a49", "#8d7a64", "#aa9a84"), np.clip(0.5 + 0.35 * (cloud - 0.5) + 2.4 * fine, 0, 1))
        strength = 0.8
    flat = normal[..., :2] - blurred(normal[..., :2], grounds.SIDE / 6)
    normal = np.dstack([flat * strength, np.ones(flat.shape[:2])])
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    colors, relief = files(f"{kind}_bark")
    save(painted if glow is None else np.dstack([painted, glow]), colors, quality=90)
    save(normal * 0.5 + 0.5, relief, quality=92)
    write_import(colors, {"compress/mode": 2} | ({} if glow is None else {"process/fix_alpha_border": False}))
    write_import(relief, {"compress/mode": 2, "compress/normal_map": 1})


# -- Files ---------------------------------------------------------------------

def files(name):
    kind, what = name.rsplit("_", 1)
    if what == "leaves":
        return [f"{OUT}{kind}_leaves.webp", f"{OUT}{kind}_leaf_map.png"]
    return [f"{OUT}{kind}_bark_albedo.webp", f"{OUT}{kind}_bark_normal.webp"]


def save(values, res, **options):
    mode = "RGBA" if values.shape[-1] == 4 else "RGB"
    image = Image.fromarray(np.rint(np.clip(values, 0.0, 1.0) * 255.0).astype(np.uint8), mode)
    image.save(asset_manifest.abs_path(res), exact=True, method=6, **options)


def write_import(res, params):
    """How Godot imports [res], if it has no .import file yet; it adds the rest itself."""
    path = asset_manifest.abs_path(res) + ".import"
    if os.path.exists(path):
        return
    params = {"mipmaps/generate": True, "detect_3d/compress_to": 0} | params
    with open(path, "w", encoding="utf-8") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n')
        for key, value in params.items():
            f.write(f"{key}={str(value).lower()}\n")


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the leaves and the barks of the trees from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*(f"{kind}_leaves" for kind in LEAVES), *(f"{kind}_bark" for kind in BARKS)]}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        kind, what = name.rsplit("_", 1)
        make_leaves(kind) if what == "leaves" else make_bark(kind)
        scans = LEAVES[kind]["scans"] if what == "leaves" else [BARKS[kind]]
        # The larch's needles and the moss are drawn here, so they have no source.
        scans = [scan for scan in scans if scan != "tufts"]
        site = {True: "https://ambientcg.com/a/", False: "https://polyhaven.com/a/"}
        details = {"source": ", ".join(site[scan[0].isupper()] + scan for scan in scans), "licence": "CC0"} if scans else {}
        manifest.record(owned[name], asset_manifest.tool_path(__file__), details)
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()
