#!/usr/bin/env python3
"""Makes the textures of the ground (#277, #282, #305; docs/design/world-building.md,
"The ground's textures") in assets/ground/ out of CC0 scans: two or more for each ground
of the continent.

    tools/generate_grounds.py                      # those that are missing or draft
    tools/generate_grounds.py --only rock_face     # one of them (repeatable)
    tools/generate_grounds.py --sheet FILE         # and a sheet: scan and texture
    godot --headless --import

It downloads the scans (SCANS, about 500 MB) once, to ~/.cache/rpg-worldgen/scans/, and
checks each file against its SHA-256. Each texture is two tiles of SIDE x SIDE pixels,
as Terrain3D wants them: <name>_albedo.webp, with the height in alpha, and
<name>_normal.webp (green is up), with the roughness in alpha. ground_textures.tres
lists them, each repeated at the real width of its scan; what lies where and how they
are mixed is in data/world/ground_mix.json. variation.webp holds four fields of smooth
noise.

Stylised, but not painted: what is only a slow stain over the tile is taken out, for it
would show the tiles; the fine noise is calmed down with a filter that keeps edges; the
shapes are made clear from the scan's heights; and the colours move most of the way to
the game's palette. The knobs are in LOOKS.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest:
tools/blender/asset_manifest.py.
"""

import argparse
import hashlib
import io
import multiprocessing
import os
import sys
import urllib.request
import zipfile

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402

PROG = "generate_grounds.py"
OUT = "res://assets/ground/"
LIST, NOISE = "ground_textures", "variation"
CACHE = os.path.join(os.path.expanduser("~"), ".cache", "rpg-worldgen", "scans")
SIDE = 1024
QUALITY = 92
AGENT = "ground-texture-fetch/1.0"

# Scans, all CC0, as their pages say (read on 2026-12-23 to 26): of Poly Haven
# (polyhaven.com/a/<scan>), with a SHA-256 for each of FILES, and of ambientCG
# (ambientcg.com/a/<scan>), with one for its zip. The width is the real one, in metres,
# that the page gives, but for those in JUDGED.
SCANS = {
    "sand_03": (2, "Charlotte Baglioni", [
        "538453033d28a64c671b89389a6ee904184af18d365adb5a15d5ea9e1eb5705b",
        "ce870ef363010e0b96faa47f3fac47982cdbb40e3a59c0fe23fa64f587f54c7f",
        "ceb075a91634f980a3956ebe4edfc3d748e3211ed19bf843612021662b32ee2f",
        "1e706101f1e9e527ec2001a1236ffd64483829c4a99b6b0852ba01ddce1f8a85",
    ]),
    "aerial_beach_01": (30, "Rob Tuytel", [
        "1803d7e2861b304bea6d2e124dcd4c657fcb93843b84c17bb2db98ce48a87e4e",
        "0f35185b7225fe2027897bb7e4586c7deb048817524f1ed104fdae7ce80bdc06",
        "1dc21f260246d0e651836d3d473e166a61370d0784bcf91e2da3e7ab7c025f9d",
        "0e4d9e1ffeba996231abffb5fbea39d5688593e0180d5cde8f91dc6e63e3e79f",
    ]),
    "coast_sand_03": (3, "Rob Tuytel", [
        "b64e5eb08f7d83d05ef2f277e67c78e4619bd1b87a34638458f03868def2fb89",
        "4f3c0865e73288670522f5c426d18e21f53bf122e88b2b61e442af94cf8cb623",
        "10870cd287cdcb13fcc3fbc4060f3fac6b3daf3223c9a2f90ec2626e1043eced",
        "b50f68d487b185030d7a2bd018308ff2555fd5cd817d48217f6449a43500eaed",
    ]),
    "brown_mud_dry": (1.3, "Rob Tuytel", [
        "5f567f61a7e139101441a1209e9c174a4f92dce489b28bb168f6bfd0ca07e411",
        "b2cc46b8497f1c4a1e9cd51883175b1ae1c4eb8862c553573efb41ca0a4088bc",
        "ad7a0128cb0adb06116802b502f9bb47f6e231efb571cbc9331db76327eabac3",
        "c882cc0da52d76a968158fff376d6685eeeaf1afe38d14a1f3949adb6d01fa56",
    ]),
    "forest_ground_05": (2, "Charlotte Baglioni", [
        "5a626d6512200a868a0c03bad046076ff07c60ab8ead6f4af9d5fa82c1bc09c6",
        "55f8c6675c20c69da33c6daa2052580746996441feae3de53c9b720b3b4fcc49",
        "698bab58ef770fa57fb96ea7256c878973532bb099492ddec5b8bbdeebe4ec1a",
        "0e9bb68ff5d12d6cbed876bcf2fb1c531e43d248e1fbee7d0d266cb3d49b4f8b",
    ]),
    "grass_ground": (2.51, "Charlotte Baglioni", [
        "4272bddc71a7fa659d1deeb13a9df8c42e68a5ac8cde7523187e4a081e028258",
        "effa95c06af273c974476d9a74a234668a1c9292f60fffb4fa40348d638ee7f3",
        "79554d3cb2c1cbf4351960e16bc6bba004fa3112d256ff1b500ac994694b5673",
        "536f0c619ba74e3b29c9d38b7e9dcdcc2d8f597acb6cf297a6c752ec9e90e082",
    ]),
    "rock_face_03": (2.7, "Dario Barresi, Rico Cilliers", [
        "644ee79df7ffbf5f6afc330b64dd3f33794bab8820915fe61ffe0c88ecfd7ece",
        "a498cef4ba6191f6959b6d03fb835263c77271948264a289af24497ab7111dec",
        "1921303981d12bccf72dd29d8a8daf823f1d9bb60400b447c64757203c1e2dad",
        "3cb398fc7e958c4a1c05428dbdb124da70ac5c62dab0820c1fada48065370d2b",
    ]),
    "marble_cliff_05": (20, "Amal Kumar", [
        "3b3cc8260290b381a0625047d8c6220f2a4ce7b1d1c7613c41cf2180288e7518",
        "98ba11141e4d6e7e12430ac1c88f388935736b68e35b7db63db9d377e9b035a3",
        "fce24f3c8de2096d58da03f2e1cd22cfe65af97de81247c23db03e7334cda7b0",
        "56ba432965085f36625bb43a29a2d53863c173e2e60d93eee17fc7331121f295",
    ]),
    "gray_rocks": (1.8, "Dimitrios Savva", [
        "01de284f33b6c075386aea11f053df4f64cd4a42cb39e6d14d6adcc22d021ffa",
        "750c5a74138c33314643e32ade98f429b10ee323eef89091b7796e1aed70a3bd",
        "d272d949e55e720c4b91bff46eed8553af1e2402128a121899a758e2116aa1bf",
        "ddb30285cf411f4840d46d5c0040e23085bded545108c1d80101343be3c69def",
    ]),
    "gravelly_sand": (2.48, "Dario Barresi", [
        "cdab7130a67bc70f8c241b9ab2cd41b731d2baf1ec533939a333573b80070dd6",
        "191985454de9403961aab2a6ffd33b6ca1e4c2715712e03f3c928a8140322719",
        "ebbb750c2112813901f424e83c901a0bb103276755beb4fb9b7df7ab0e0732fc",
        "c25baa34c381fcf18fbb132bc52a2eb8ec0fc339f0b30f3585defc06cc34a972",
    ]),
    "dry_ground_rocks": (4, "Rob Tuytel", [
        "ebfb8b98b48a4fcafac354d1e206944824c549e93ea6d977f69664f0dc3dbb6a",
        "6e4d9e19c8fb010aaebf7b95105d8b501c08590a0e03e0dbcc8cf98886edae4e",
        "b50476ee925418fe81560bc0b2cb709f7f2d0309eed4e4ada89c6f47330f018f",
        "b7dfe54e5e4585f8b07298f0f882db82d7edf59daeb1136091e7af7d24d0f8f5",
    ]),
    "rocks_ground_01": (2, "Rob Tuytel", [
        "3397689c36be4fda00da2649fd81983fbcd6f5664189086a42ad404d6281bd48",
        "5aec5c7e172b5c808c14756c2989632d55db8735d7d81da3c883645ad0324d7d",
        "1b0fb23657be81ff1c7eb1dc09fe9bcf74126638fea22feda4a913999d615c0b",
        "d81e3fa663a7bcc0b4d120f1aab0b870fba7074908d7e9a848900b9ce8047173",
    ]),
    "mud_cracked_dry_03": (1.5, "Dario Barresi, Dimitrios Savva", [
        "5f711035ea182d94791259b22576eb4f54912e3f1d56786dcc391982f6f764b4",
        "cb3d9760fa63ff49406fd75d6494b7840e44ee9b75ba05a4d81e0b7300c12582",
        "71b433724f721c6e0f6e84b777dd75845db1975a18e6e37fa2cb5334b5ec4a1e",
        "da28c56e6236e9d8d22dd555257b65ba2f394bc4cce5dec5e29069e939b6b122",
    ]),
    "red_dirt_mud_01": (1.5, "Rob Tuytel", [
        "d5367afb82bd4fc09ec234e0c09ec43a7f6fc14dbe0469fe5ed7045b7660631e",
        "9b36e56a9f156897262f0c37487804cf30e8699cd4e633ef2457d33859c54077",
        "8c1b62fe6e5f3b4d4fcc77c76b85860e1be4abf5bb9029d56877603177cbf95c",
        "b988eba9ddd7eac0b513f887f1c0835df2072da7d4df386731c0639ae8c12500",
    ]),
    "forest_leaves_03": (2.3, "Rob Tuytel, Dimitrios Savva", [
        "638aa3006c508566fae0b78bb0f87ab8a3e7c89dd37d7a25966a4b8dd288c651",
        "d2d3194cacf1b7cc424304626bbf7d05d556633dae92cfeadd73c1f6b8c3d73f",
        "0a9141b7cad8a46ad7f56dcdfd351e06ab2f475af44abdd1311c913cff0bc2c3",
        "4a5eddf95d5f8a312bd994cced98ed5dddf4441822bfc7b93f128c8fc4b716ef",
    ]),
    "dry_decay_leaves": (2, "Amal Kumar", [
        "4dc7dde86f3db0df3566ca0ae77390000e979db31fbdc861796d2e516e6ad04e",
        "76cbbca571145f9facf93db819cb909282df6bde8b81f82b5708be912611c5e1",
        "cb2c67afd74d3b955c6eb7b104015272767d10ac963315ea8a20ddbf6e83c0cd",
        "bd4214e3302d084baa29e6327905fed26c530618a16a3937f26f42d73c30fb91",
    ]),
    "forrest_ground_03": (2, "Rob Tuytel", [
        "187a8e33773473939c0e85b5e10ae94eb9e8d91463ab8b74e122d833d2d84dc6",
        "dcc26b4fd27a8e1f1f14558214fbaf1d68a61d9b569eee805793498e4b30098c",
        "1833458cb36e03ab3a4024b6c330f9e1ef6191d9fd841e1b59634267516a7a3c",
        "dff902d1c80bca611720f579ad2701971a3cf41b223295e641d8d603889e299e",
    ]),
    "rocks_ground_06": (3, "Rob Tuytel", [
        "5b06a7f9bb84b0422c7a57b67692bfda163a2fbc0bccc23e55161db793830004",
        "91b6380756a90e3c563b3ad094de242e7fe6ecdbca7bcf668bf148752139857b",
        "f1380f92fed4b199a30bc474b57cf7b2bd2dd6ba0d6c823623e5a5e869a99ad5",
        "6b4305c107852db650062db9e8f7d0dabda20dcee0b224dc5238051ebc7da520",
    ]),
    "rock_ground_02": (3, "Rob Tuytel", [
        "c8d35e03a2d2b2dfb39d686e44e45b9ceff3bdc5e9ed9e82393997b1d2a48880",
        "661b107c1abcd82c7447f8c49238b504f02e8d12aa0406c029410f8073f12ba5",
        "2a43e10206f57ff45306fa0389b0e99b7e9babde7f043a0b4ad79bc07f5cc06d",
        "bca3190cffa712acb14379a3a63cda569ec23a8ecdd4047ed667b72c6cf8e9b7",
    ]),
    "ganges_river_pebbles": (2.16, "Amal Kumar", [
        "4284c19b6a546c8536a2d5383e5dcdbbae83ab6c2c337c7a0fb25284b0bea419",
        "c73e2ea059f50f25d7f8dd719048d26bc0ca355d3009b0ef806898531231d03b",
        "0eff7b74b212195259a5b84daaa06bf57f8d4cb22ff9c568dd89bccc1b0a55dc",
        "fdbb9d22cf6eaa573598c28b08a90d25a43cf23d363192a29a5fa91fd7a3fe1e",
    ]),
    "snow_03": (2, "Rob Tuytel", [
        "5ea976f2bcfaebff4b725e4ca1fc02d4ffd9f5c2f972cb7ff10473991bf390f7",
        "b4db0799b1130a7b44eb9f8d24ce1768f144de953c1394ea30fcb3b69da1c9dc",
        "3c46bfab5849e86d9ecb018e9b3ec6ec1a0010f7636c34e94dc27a4d7de76301",
        "ab3da6a803ed31b3016674694ca37ec381284c939d4727c4bba085332bdfcbff",
    ]),
    "dry_river_pebbles": (2, "Amal Kumar", [
        "f3d3b581bffc78be28b1eb4b73101bff574841944fb6867be901b3bc03d1bda7",
        "d92c80789c6bfc07a5139832a1c4c26014bbb4754b579a1559b3e04efdfd8ad2",
        "6a8bda9f85511b20427d86eab51cf27ccf5f3c28613668f21bc3bf3c518d8872",
        "335c190a4cea4192de8a16d6b73cb5e8f6ee25f861d4f204d158c252602218bf",
    ]),
    "floor_pebbles_01": (3, "Rob Tuytel", [
        "2ae79eca983e17255455af66fe35f64fe408bebe32a1e60f6a84dcaf4eb3596c",
        "b2f6ecc9e8e252006b0763c83331b3733417b1df6aff9b4873d4b6c9161d4ca3",
        "ec2eb50085b37e6cd918e8dc091d5d486f21f06e8da6f4e25a12ca1ed6571a0f",
        "5bfd07aa2ad43f7a5850e205833ca0def1a853f9be4259994cf09d92527ea5b4",
    ]),
    "damp_beach_sand_02": (1.87, "Dimitrios Savva", [
        "9c502efd588ac0d89d4b983a3287e88a7d627d85407729a6a08f9e259cef19e7",
        "5ccb06ef5c6b3695d91c250fb4393aac414f25a428e5445a217240bde5397cfe",
        "43c608b8bd48e95045c3cab22ba421397a65ac889288fdf3fb95dd72f18a1505",
        "2a175a3990ff68acb869fc87e407130c1bffc9c8fd712c988078b0c9fc743dc3",
    ]),
    "low_tide_rocks": (2.17, "Dimitrios Savva", [
        "69c2f628ac3802a55df5c39776bdb9ba0c7d1d8e98c91ef904133c5f203e73fc",
        "608935ab834ee2d51d6489ed21ce6bf1ed87183f7a5c801b25b09246e026a663",
        "cfcf5e2a2b3a03063a8b5d1bbaf6295a020008f023fde87f7df4969f7c1f0d85",
        "6475e8661acdb834c4c2f762338b2505471b0ceae78ad73080f18591094c3049",
    ]),
    "cobblestone_floor_001": (2.4, "Rob Tuytel", [
        "cb290db525b86cb9ce398fc42b5547ee79943b68fa2e35c9cf2c4ad3abd3f3bc",
        "f4a33714608a5ebf0895084a3821d64619f3e565f8840716177cd5be9655f50b",
        "933b01765a5eb4851ce00eec7d657e005a89a0e5d45ab562cac999f36b16875a",
        "e4b821435c92f50438c6aeb82b580abf6ce05f3e07e3d02820d94baeb0bb70c2",
    ]),
    "Ground055L": (3, "Lennart Demes", ["de1bd38a9dcc7f1fa5275a457a163e505ac13592d58fe37829033341ddee6686"]),
    "ScatteredLeaves009": (1.7, "Lennart Demes", ["20e163a34c3d263d60329ee21f58c746dfff315afe26c94d57e31e536a1cb0dd"]),
    "Ground037": (2.1, "Lennart Demes", ["defa9f880ec692eb3ef5435fd7bc7b8721c0d577f7824ea18ac68537f01ab65b"]),
    "Ground076": (2.5, "Lennart Demes", ["6084b9e2c9f3bb81cb319d3b612aee635ff6fe5e32116deea82162ad072bacd4"]),
    "Snow014": (2, "Lennart Demes", ["363ceceed3287d14e8d7f7c118a6c9f76370cd3e9930e7ff5cb7bef477ef5330"]),
}
# ambientCG gives no width for these: judged by eye, by the fir needles and thin roots of the
# one, and by the tufts of grass in the snow of the other.
JUDGED = ("Ground076", "Snow014")
FILES = {"diff": "jpg/2k/{0}/{0}_diff_2k.jpg", "normal": "jpg/2k/{0}/{0}_nor_gl_2k.jpg",
         "arm": "jpg/2k/{0}/{0}_arm_2k.jpg", "height": "png/2k/{0}/{0}_disp_2k.png"}
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/"
# In a zip of ambientCG. Of "arm" only the shade in hollows is used, its first channel.
ZIPPED = {"diff": "{0}_2K-JPG_Color.jpg", "normal": "{0}_2K-JPG_NormalGL.jpg",
          "arm": "{0}_2K-JPG_AmbientOcclusion.jpg", "height": "{0}_2K-JPG_Displacement.jpg"}
ZIP_URL = "https://ambientcg.com/get?file="

# What data/world/ground_mix.json mixes, by these names. For each texture: its scan; the
# colours of its darkest to its lightest places; how much of the scan's own colour is
# kept beside them; how much of its fine noise; how strongly shapes are brought out; the
# size of those shapes in metres; above which size (metres) stains are taken out, by
# default a ninth of the tile, and once more at the end (even), for the shades that the steps
# before bring back; how dark its hollows are, by default 0.45; how strong the
# normals are; and its roughness, from hollow to height.
LOOKS = {
    "sand_firm": dict(scan="sand_03", colours=[(172, 134, 84), (203, 164, 109), (216, 181, 126), (229, 200, 150)],
                      own=0.1, fine=0.9, shapes=0.04, size=0.12, hollows=0.15, normal=1.6, rough=(0.95, 0.88)),
    "sand_ripples": dict(scan="aerial_beach_01", colours=[(146, 108, 66), (192, 152, 99), (217, 181, 127), (238, 213, 168)],
                         own=0.1, fine=0.6, shapes=0.10, size=0.5, normal=1.0, rough=(0.95, 0.88)),
    "sand_shells": dict(scan="coast_sand_03", colours=[(160, 122, 78), (212, 176, 126), (234, 208, 166), (250, 238, 216)],
                        own=0.35, fine=0.4, shapes=0.12, size=0.03, hollows=0.2, normal=1.0, rough=(0.95, 0.7)),
    "soil_crumbs": dict(scan="brown_mud_dry", colours=[(56, 43, 29), (104, 81, 54), (141, 113, 78), (184, 156, 117)],
                        own=0.35, fine=0.35, shapes=0.12, size=0.03, stains=0.1, normal=1.0, rough=(1.0, 0.85)),
    "soil_firm": dict(scan="forest_ground_05", colours=[(76, 59, 41), (112, 88, 60), (137, 109, 76), (172, 144, 106)],
                      own=0.3, fine=0.45, shapes=0.10, size=0.06, normal=1.0, rough=(0.98, 0.85)),
    "soil_turf": dict(scan="grass_ground", colours=[(64, 68, 38), (96, 104, 55), (122, 127, 70), (160, 156, 98)],
                      own=0.3, fine=0.45, shapes=0.12, size=0.06, stains=0.1, normal=1.0, rough=(1.0, 0.9)),
    "rock_face": dict(scan="rock_face_03", colours=[(82, 73, 65), (122, 111, 98), (152, 139, 122), (192, 178, 156)],
                      own=0.6, fine=0.4, shapes=0.18, size=0.12, normal=1.1, rough=(0.95, 0.75)),
    "rock_cliff": dict(scan="marble_cliff_05", colours=[(68, 65, 61), (111, 107, 100), (141, 135, 126), (175, 167, 154)],
                       own=0.2, fine=0.5, shapes=0.14, size=0.7, normal=1.0, rough=(0.95, 0.75)),
    "rock_scree": dict(scan="gray_rocks", colours=[(48, 41, 36), (112, 101, 88), (148, 135, 118), (190, 177, 156)],
                       own=0.5, fine=0.3, shapes=0.12, size=0.05, normal=1.2, rough=(0.95, 0.75)),
    "sand_grit": dict(scan="gravelly_sand", colours=[(138, 98, 60), (202, 162, 107), (219, 184, 130), (243, 220, 180)],
                      own=0.35, fine=0.8, shapes=0.10, size=0.03, hollows=0.3, normal=1.2, rough=(0.95, 0.85)),
    "soil_cracked": dict(scan="dry_ground_rocks", colours=[(62, 48, 33), (119, 94, 64), (149, 122, 85), (194, 170, 132)],
                         own=0.4, fine=0.5, shapes=0.12, size=0.04, stains=0.15, normal=1.2, rough=(1.0, 0.85)),
    "rock_rubble": dict(scan="rocks_ground_01", colours=[(66, 57, 48), (118, 106, 91), (152, 139, 121), (198, 185, 164)],
                        own=0.8, fine=0.35, shapes=0.12, size=0.08, stains=0.35, normal=1.2, rough=(0.95, 0.75)),
    "desert_ripples": dict(scan="Ground055L", colours=[(150, 98, 56), (197, 142, 88), (214, 163, 107), (234, 194, 142)],
                           own=0.05, fine=0.6, shapes=0.14, size=0.05, stains=0.12, hollows=0.2, normal=1.0, rough=(0.95, 0.88)),
    "desert_crust": dict(scan="mud_cracked_dry_03", colours=[(122, 82, 50), (188, 140, 94), (210, 166, 119), (230, 194, 150)],
                         own=0.4, fine=0.5, shapes=0.10, size=0.05, stains=0.25, normal=0.9, rough=(1.0, 0.85)),
    "desert_gravel": dict(scan="red_dirt_mud_01", colours=[(116, 74, 46), (172, 118, 74), (200, 148, 99), (228, 188, 142)],
                          own=0.45, fine=0.45, shapes=0.12, size=0.03, stains=0.12, normal=1.1, rough=(0.95, 0.8)),
    "straw": dict(scan="ScatteredLeaves009", colours=[(84, 68, 40), (140, 117, 70), (172, 149, 94), (208, 189, 134)],
                  own=0.25, fine=0.45, shapes=0.12, size=0.03, stains=0.12, even=0.085, normal=1.0, rough=(1.0, 0.85)),
    "leaves_small": dict(scan="forest_leaves_03", colours=[(40, 30, 19), (88, 66, 40), (122, 94, 58), (166, 136, 88)],
                         own=0.5, fine=0.4, shapes=0.12, size=0.04, stains=0.15, even=0.055, normal=1.0, rough=(1.0, 0.75)),
    "leaves_large": dict(scan="dry_decay_leaves", colours=[(66, 40, 24), (116, 76, 45), (148, 100, 60), (188, 140, 90)],
                         own=0.35, fine=0.4, shapes=0.12, size=0.06, stains=0.2, even=0.045, normal=1.1, rough=(1.0, 0.75)),
    "needles": dict(scan="forrest_ground_03", colours=[(62, 43, 28), (108, 77, 49), (138, 102, 66), (178, 142, 98)],
                    own=0.35, fine=0.7, shapes=0.12, size=0.03, stains=0.12, even=0.1, normal=1.0, rough=(1.0, 0.88)),
    "moss": dict(scan="Ground037", colours=[(46, 50, 28), (82, 88, 46), (109, 114, 61), (152, 151, 90)],
                 own=0.15, fine=0.4, shapes=0.14, size=0.05, stains=0.12, even=0.105, normal=1.1, rough=(1.0, 0.9)),
    "roots": dict(scan="Ground076", colours=[(46, 33, 22), (96, 70, 45), (130, 97, 62), (176, 144, 102)],
                  own=0.5, fine=0.45, shapes=0.16, size=0.06, stains=0.2, even=0.125, normal=1.3, rough=(1.0, 0.8)),
    "scree_blocks": dict(scan="rocks_ground_06", colours=[(66, 58, 50), (118, 107, 93), (150, 137, 119), (196, 182, 159)],
                         own=0.4, fine=0.35, shapes=0.14, size=0.12, stains=0.45, normal=1.2, rough=(0.95, 0.75)),
    "gravel": dict(scan="rock_ground_02", colours=[(58, 52, 45), (108, 99, 86), (142, 131, 114), (188, 176, 155)],
                   own=0.35, fine=0.4, shapes=0.14, size=0.04, stains=0.15, even=0.15, normal=1.2, rough=(0.95, 0.75)),
    "river_pebbles": dict(scan="ganges_river_pebbles", colours=[(54, 50, 46), (110, 104, 95), (148, 140, 127), (208, 200, 184)],
                          own=0.8, fine=0.35, shapes=0.10, size=0.06, stains=0.3, even=0.108, normal=1.1, rough=(0.9, 0.6)),
    "snow_soft": dict(scan="Snow014", colours=[(196, 208, 226), (218, 227, 239), (229, 236, 244), (241, 244, 247)],
                      own=0.0, fine=0.4, shapes=0.12, size=0.08, stains=0.25, hollows=0.1, normal=1.3, rough=(0.9, 0.7)),
    "snow_crust": dict(scan="snow_03", colours=[(200, 212, 230), (219, 228, 240), (230, 237, 245), (243, 246, 249)],
                       own=0.0, fine=0.35, shapes=0.12, size=0.06, stains=0.2, hollows=0.15, normal=0.8, rough=(0.9, 0.65)),
    "river_cobbles": dict(scan="dry_river_pebbles", colours=[(44, 41, 38), (98, 93, 85), (138, 130, 118), (196, 188, 172)],
                          own=0.35, fine=0.35, shapes=0.14, size=0.12, stains=0.35, even=0.2, normal=1.2, rough=(0.9, 0.55)),
    "shingle": dict(scan="floor_pebbles_01", colours=[(74, 66, 56), (134, 124, 108), (170, 160, 142), (216, 208, 192)],
                    own=0.6, fine=0.4, shapes=0.14, size=0.04, stains=0.15, even=0.15, normal=1.3, rough=(0.9, 0.6)),
    "mud": dict(scan="damp_beach_sand_02", colours=[(50, 42, 32), (84, 72, 55), (100, 87, 67), (122, 108, 85)],
                own=0.15, fine=0.7, shapes=0.08, size=0.06, stains=0.2, even=0.2, hollows=0.3, normal=2.2, rough=(0.55, 0.75)),
    "sand_coarse": dict(scan="low_tide_rocks", colours=[(92, 74, 52), (146, 124, 92), (168, 146, 112), (208, 190, 158)],
                        own=0.35, fine=0.8, shapes=0.10, size=0.03, stains=0.12, even=0.12, hollows=0.3, normal=1.2, rough=(0.95, 0.75)),
    "cobbles": dict(scan="cobblestone_floor_001", colours=[(58, 52, 44), (112, 104, 92), (146, 137, 122), (186, 176, 158)],
                    own=0.6, fine=0.4, shapes=0.14, size=0.09, stains=0.4, normal=1.2, rough=(0.95, 0.65)),
}


# -- Scans ---------------------------------------------------------------------

def download(url, file, digest):
    """The path of [file] in the cache, downloaded if it is not there yet."""
    os.makedirs(CACHE, exist_ok=True)
    path = os.path.join(CACHE, file)
    if not os.path.exists(path):
        print(f"{PROG}: downloading {url}", flush=True)
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=120) as answer:
            data = answer.read()
        with open(path + ".part", "wb") as f:
            f.write(data)
        os.replace(path + ".part", path)
    with open(path, "rb") as f:
        got = hashlib.sha256(f.read()).hexdigest()
    if got != digest:
        sys.exit(f"{PROG}: {path} is not the file that was checked: its SHA-256 is {got}, not {digest}")
    return path


def of_ambientcg(scan):
    return len(SCANS[scan][2]) == 1


def fetch(scan):
    """{kind: a picture that can be opened}, for each of FILES of [scan]."""
    digests = SCANS[scan][2]
    if of_ambientcg(scan):
        with zipfile.ZipFile(download(f"{ZIP_URL}{scan}_2K-JPG.zip", f"{scan}_2K-JPG.zip", digests[0])) as packed:
            return {kind: io.BytesIO(packed.read(name.format(scan))) for kind, name in ZIPPED.items()}
    return {kind: download(URL + name.format(scan), os.path.basename(name.format(scan)), digest)
            for (kind, name), digest in zip(FILES.items(), digests)}


def read(source):
    """A picture as numbers from 0 to 1, SIDE x SIDE, with its channels last."""
    with Image.open(source) as picture:
        values = np.asarray(picture)
    values = values.astype(np.float32) / (65535.0 if values.dtype != np.uint8 else 255.0)
    if values.ndim == 2:
        values = values[..., None]
    every = values.shape[0] // SIDE
    return values.reshape(SIDE, every, SIDE, every, -1).mean(axis=(1, 3))


# -- Stylising -----------------------------------------------------------------

def blurred(values, sigma):
    """Over the edges of the tile too, as it repeats. [sigma] in pixels."""
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE), np.fft.rfftfreq(SIDE), indexing="ij")
    keep = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx ** 2 + fz ** 2))
    if values.ndim == 3:
        return np.stack([blurred(values[..., i], sigma) for i in range(values.shape[-1])], axis=-1)
    return np.fft.irfft2(np.fft.rfft2(values) * keep, (SIDE, SIDE)).astype(np.float32)


def calmed(values, sigma, edge):
    """Smooth where [values] differ by less than about [edge], sharp where they differ
    by more: a guided filter of the picture by itself."""
    mean = blurred(values, sigma)
    spread = np.maximum(blurred(values * values, sigma) - mean * mean, 0.0)
    keep = spread / (spread + edge * edge)
    return blurred(keep, sigma) * values + blurred(mean * (1.0 - keep), sigma)


def spread_out(values, low=1.0, high=99.0):
    """[values] from 0 to 1, but for the few that lie outside those percentages."""
    a, b = np.percentile(values, [low, high])
    return np.clip((values - a) / max(b - a, 1e-6), 0.0, 1.0)


def without_stains(values, sigma):
    """Without what changes slowly over the tile, which would show as a pattern from
    afar. The shader mixes the ground at those sizes itself."""
    return values - blurred(values, sigma) + values.mean(axis=(0, 1))


def ramp(colours, t):
    at = np.linspace(0.0, 1.0, len(colours))
    return np.stack([np.interp(t, at, [colour[i] / 255.0 for colour in colours]) for i in range(3)], axis=-1)


def stylise(name):
    """(the colour with the height, the normal with the roughness) of a texture."""
    look = LOOKS[name]
    return restyled(look, fetch(look["scan"]), SCANS[look["scan"]][0])


def restyled(look, scan, wide):
    """The same of the pictures in [scan], by FILES, that are [wide] metres across, with a [look] as in LOOKS."""
    metre = SIDE / wide
    shape = max(look["size"] * metre, 2.0)
    stain = look.get("stains", wide / 9.0) * metre

    height = without_stains(read(scan["height"])[..., 0], stain)
    height = spread_out(calmed(height, 3.0, 0.25 * height.std()))
    # Where the ground stands out of what is round it, and where it lies lower.
    form = height - blurred(height, shape)
    form = np.tanh(form / (1.5 * form.std() + 1e-6))

    colour = without_stains(read(scan["diff"])[..., :3], stain)
    light = colour.mean(axis=-1)
    calm = calmed(calmed(light, 2.0, 0.05), 5.0, 0.05)
    light = spread_out(calm + look["fine"] * (light - calm), 0.5, 99.5)
    # As much light as shade, whatever the scan had, and then the shapes over it.
    light = np.clip(light - np.median(light) + 0.5 + look["shapes"] * form, 0.0, 1.0)
    painted = ramp(look["colours"], light)
    tint = blurred(colour - colour.mean(axis=-1, keepdims=True), 3.0)
    tint -= tint.mean(axis=(0, 1))
    painted += look["own"] * 1.6 * tint
    arm = read(scan["arm"])
    painted *= 1.0 - look.get("hollows", 0.45) * (1.0 - arm[..., :1])

    if "even" in look:
        painted, height = (without_stains(values, look["even"] * metre) for values in (painted, height))

    normal = read(scan["normal"])[..., :3] * 2.0 - 1.0
    flat = normal[..., :2] - blurred(normal[..., :2], SIDE / 6.0)
    flat = look["normal"] * (look["fine"] * flat + (1.0 - look["fine"]) * blurred(flat, 1.8))
    normal = np.dstack([flat, np.full(flat.shape[:2], 1.0)])
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    low, high = look["rough"]
    rough = low + (high - low) * np.clip(0.5 + 0.5 * form, 0.0, 1.0)
    return np.dstack([painted, height]), np.dstack([normal * 0.5 + 0.5, rough])


def variation():
    """Four fields of smooth noise that repeat, each from 0 to 1 with a half in the
    middle: large shapes with smaller ones on them."""
    rng = np.random.default_rng(277)
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE) * SIDE, np.fft.rfftfreq(SIDE) * SIDE, indexing="ij")
    f = np.hypot(fx, fz)
    keep = np.where((f >= 3.0) & (f <= 260.0), np.maximum(f, 1.0) ** -1.75, 0.0)
    fields = []
    for _ in range(4):
        field = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((SIDE, SIDE))) * keep, (SIDE, SIDE))
        fields.append(np.clip(0.5 + field / (5.0 * field.std()), 0.0, 1.0))
    return np.dstack(fields)


# -- Files ---------------------------------------------------------------------

def files(name):
    if name == LIST:
        return [OUT + LIST + ".tres"]
    if name == NOISE:
        return [OUT + NOISE + ".webp"]
    return [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")]


def save(values, res, **options):
    picture = Image.fromarray(np.rint(np.clip(values, 0.0, 1.0) * 255.0).astype(np.uint8), "RGBA")
    # "exact" keeps the colour where the alpha is 0: it is not transparency here.
    picture.save(asset_manifest.abs_path(res), exact=True, method=6, **options)


def list_text():
    """ground_textures.tres: the textures, numbered in the order of LOOKS."""
    sources, assets = "", ""
    for i, (name, look) in enumerate(LOOKS.items()):
        for kind in ("albedo", "normal"):
            sources += f'[ext_resource type="Texture2D" path="{OUT}{name}_{kind}.webp" id="{name}_{kind}"]\n'
        assets += (f'[sub_resource type="Terrain3DTextureAsset" id="{name}"]\nname = "{name}"\nid = {i}\n'
                   f'albedo_texture = ExtResource("{name}_albedo")\nnormal_texture = ExtResource("{name}_normal")\n'
                   f"uv_scale = {1.0 / SCANS[look['scan']][0]:.6g}\n\n")
    listed = ", ".join(f'SubResource("{name}")' for name in LOOKS)
    return (f'[gd_resource type="Terrain3DAssets" format=3]\n\n{sources}\n{assets}[resource]\n'
            f'texture_list = Array[Terrain3DTextureAsset]([{listed}])\n')


def make(name):
    """Writes the files of a texture, and gives what the manifest says of its source."""
    out = files(name)
    if name == NOISE:
        save(variation(), out[0], quality=100, lossless=True)
        return {}
    if name == LIST:
        with open(asset_manifest.abs_path(out[0]), "w", encoding="utf-8") as f:
            f.write(list_text())
        return {}
    for values, path in zip(stylise(name), out):
        save(values, path, quality=QUALITY)
    scan = LOOKS[name]["scan"]
    site = "https://ambientcg.com/a/" if of_ambientcg(scan) else "https://polyhaven.com/a/"
    details = {"source": site + scan, "licence": "CC0", "width_m": SCANS[scan][0]}
    return details | ({"width_is": "judged by eye"} if scan in JUDGED else {})


def sheet(path):
    """The scans as they are, over the textures made of them, a metre and a half wide."""
    side, across, rows = 384, 9, []
    for first in range(0, len(LOOKS), across):
        for of_scan in (True, False):
            row = np.zeros((side, across * side, 3), np.uint8)
            for i, name in enumerate(list(LOOKS)[first:first + across]):
                scan = LOOKS[name]["scan"]
                with Image.open(fetch(scan)["diff"] if of_scan else asset_manifest.abs_path(files(name)[0])) as picture:
                    wide = round(picture.width * min(1.5 / SCANS[scan][0], 1.0))
                    tile = picture.convert("RGB").crop((0, 0, wide, wide)).resize((side, side), Image.LANCZOS)
                row[:, i * side:(i + 1) * side] = np.asarray(tile)
            rows.append(row)
    Image.fromarray(np.vstack(rows)).save(path)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the ground from CC0 scans.")
    asset_manifest.add_arguments(parser)
    parser.add_argument("--sheet", metavar="FILE", help="also write a picture of the scans and the textures beside each other")
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*LOOKS, NOISE, LIST]}
    build = manifest.select(PROG, owned, args)
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    with multiprocessing.Pool(min(len(LOOKS), os.cpu_count() // 2)) as pool:
        made = dict(zip(build, pool.map(make, build)))
    for name in build:
        print(f"{PROG}: made {name}", flush=True)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), made[name])
    if args.sheet:
        sheet(args.sheet)


if __name__ == "__main__":
    main()
