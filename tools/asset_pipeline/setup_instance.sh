#!/usr/bin/env bash
# Prepares a fresh rented GPU instance (vast.ai) for the AI asset pipeline;
# docs/ASSET_PIPELINE.md is the runbook.
#
#     tools/asset_pipeline/setup_instance.sh [--dry-run] [--extensions-archive FILE]
#
# Run it on the instance, from a clone of this repo. It checks the GPU, the
# CUDA toolkit and the disk; finds conda (a Miniforge in /opt/miniforge3, as
# vast.ai images have, or the conda on PATH) or installs Miniforge; installs
# TRELLIS.2's environment (the conda env "trellis2": PyTorch 2.6 on CUDA
# 12.4), its compiled extensions and flash-attn, then Pixal3D into it, which
# also brings the diffusers version Z-Image Turbo needs; installs
# gltf-transform, which compresses the models; and downloads every model's
# weights, each pinned to the revision the pipeline was written against. It
# takes no keys: every weight it fetches is public and ungated. It never
# fetches RMBG-2.0 or MoGe-2, whose licences are non-commercial
# (docs/design/art-direction.md, "AI pipeline licences").
#
# Each finished step leaves a marker in $WORK/.rpg_setup/ holding what it
# installed, and a rerun skips every step whose marker matches; delete a
# marker to redo its step. Redoing the TRELLIS.2 step rebuilds the env, so it
# also redoes the steps that install into it.
#
# --extensions-archive FILE unpacks the compiled extensions (natten, cumesh,
# o_voxel, nvdiffrast, nvdiffrec_render, flex_gemm) from FILE, a .tar.zst of
# them as they are in the env's site-packages, instead of compiling them (about
# 45 minutes). Its name ends in -smNN.tar.zst, NN the compute capability it was
# built for; on any other GPU, or when they don't load, it compiles them.
#
# --dry-run checks nothing and installs nothing: it prints the plan, with the
# steps a rerun would skip, the conda it would use and what it would do with
# the extensions archive.
#
# Afterwards: source $WORK/rpg_env.sh, then the commands it prints.
set -euo pipefail

WORK="${WORK:-/workspace}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_NAME="trellis2"
STATE="$WORK/.rpg_setup"
ENV_FILE="$WORK/rpg_env.sh"
MIN_VRAM_MB=23000
MIN_DISK_GB=120
# Where to look for a Miniforge before the conda on PATH: vast.ai's images
# have one in /opt/miniforge3, which is not on PATH in a non-interactive shell.
CONDA_DIRS="${RPG_CONDA_DIRS:-/opt/miniforge3 $WORK/miniforge3}"
MINIFORGE_URL="https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh"

# Pinned versions (read on 2026-12-13 for #42, and 2026-12-14 for #87).
TRELLIS2_URL="https://github.com/microsoft/TRELLIS.2.git"
TRELLIS2_COMMIT="75fbf0183001ed9876c8dbb35de6b68552ee08bd"
PIXAL3D_URL="https://github.com/TencentARC/Pixal3D.git"
PIXAL3D_COMMIT="f7cf38429b0bd264f1995f0f8743a88b1c728b94"
# Pixal3D's requirements.txt asks for MoGe unpinned and trimesh==4.10.1;
# MoGe 3 needs trimesh>=4.11. The pipeline installs a copy of that file
# with MoGe pinned and the trimesh the first run worked with. (MoGe's code
# is MIT; its weights, which the pipeline never loads, are not.)
MOGE_URL="git+https://github.com/microsoft/MoGe.git"
MOGE_COMMIT="7ff472ddecc2f05fa2efc5396337b3e0de5f7247"
PIXAL3D_TRIMESH="trimesh==4.10.1"
TRIMESH="trimesh==4.11.5"
UTILS3D_WHEEL="https://github.com/LDYang694/Storages/releases/download/20260430/utils3d-0.0.2-py3-none-any.whl"
EINOPS="einops==0.8.1"
NATTEN_VERSION="0.21.0"
# TRELLIS.2's version; the prebuilt wheel is for torch 2.6, CUDA 12, Python 3.10.
FLASH_ATTN_VERSION="2.7.3"
FLASH_ATTN_WHEELS="https://github.com/Dao-AILab/flash-attention/releases/download/v$FLASH_ATTN_VERSION"
# images_to_3d.py compresses each model with it (about 48 -> 8 MB).
GLTF_TRANSFORM_VERSION="4.5.1"
# The compiled extensions, and how to check they load.
EXTENSIONS="natten cumesh o_voxel nvdiffrast nvdiffrec_render flex_gemm"
EXTENSIONS_IMPORT="import natten, cumesh, o_voxel, nvdiffrast.torch, nvdiffrec_render, flex_gemm"
# Hugging Face models: repo, revision, where to put it ("cache" for the
# Hugging Face cache, where from_pretrained() finds it by name), and files to
# leave out ("-" for none): Z-Image Turbo's showcase images, and Pixal3D's
# multi-view weights, which the pipeline does not use. About 59 GB in all;
# when that changes, so does DOWNLOAD_GB in vast_session.py.
MODELS=(
	"Tongyi-MAI/Z-Image-Turbo f332072aa78be7aecdf3ee76d5c247082da564a6 cache assets/*"
	"TencentARC/Pixal3D b0cb2e1b794cab9aa0ac38a95d794a4d9337437f $WORK/weights/Pixal3D *_mv.*"
	"ZhengPeng7/BiRefNet e2bf8e4460fc8fa32bba5ea4d94b3233d367b0e4 cache -"
	"camenduru/dinov3-vitl16-pretrain-lvd1689m 3c276edd87d6f6e569ff0c4400e086807d0f3881 cache -"
)

usage() { echo "usage: tools/asset_pipeline/setup_instance.sh [--dry-run] [--extensions-archive FILE]" >&2; exit 2; }
say() { echo "setup_instance.sh: $*"; }
fail() { echo "setup_instance.sh: $*" >&2; exit 1; }

DRY_RUN=false
ARCHIVE=""
while [ $# -gt 0 ]; do
	case "$1" in
		--dry-run) DRY_RUN=true ;;
		--extensions-archive) [ $# -ge 2 ] || usage; ARCHIVE="$2"; shift ;;
		--extensions-archive=*) ARCHIVE="${1#*=}" ;;
		*) usage ;;
	esac
	shift
done

step() {
	# step NAME STAMP DESCRIPTION COMMAND...: runs COMMAND (prints it, with
	# --dry-run) unless $STATE/NAME holds STAMP, then writes STAMP there.
	local name="$1" stamp="$2" what="$3"
	shift 3
	local marker="$STATE/$name"
	if [ -f "$marker" ] && [ "$(cat "$marker")" = "$stamp" ]; then
		say "== $what"
		say "   skip: already done (delete $marker to redo it)"
		return
	fi
	say "== $what"
	if [ "$DRY_RUN" = true ]; then
		echo "    $*"
		return
	fi
	"$@"
	mkdir -p "$STATE"
	echo "$stamp" >"$marker"
}

gpu_sm() {
	# The GPU's compute capability without the dot (89 for 8.9), or nothing.
	command -v nvidia-smi >/dev/null || return 0
	nvidia-smi --query-gpu=compute_cap --format=csv,noheader 2>/dev/null | head -n 1 | tr -dc '0-9' || true
}

check_machine() {
	command -v nvidia-smi >/dev/null || fail "no nvidia-smi: this needs an NVIDIA GPU instance"
	local vram cap
	vram="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n 1 | tr -d ' ')"
	cap="$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader | head -n 1 | tr -d ' ')"
	say "GPU: $(nvidia-smi --query-gpu=name --format=csv,noheader | head -n 1), ${vram} MB, compute capability $cap"
	[ "$vram" -ge "$MIN_VRAM_MB" ] || fail "the GPU has ${vram} MB; Pixal3D needs 24 GB (see docs/ASSET_PIPELINE.md)"
	case "$cap" in
		7.*|8.*|9.0) ;;
		*) fail "compute capability $cap is not supported by PyTorch 2.6 on CUDA 12.4, which TRELLIS.2 installs; rent an RTX 4090, L40S, A6000, A100 or H100 (docs/ASSET_PIPELINE.md)" ;;
	esac
	command -v nvcc >/dev/null || fail "no nvcc: pick an image with the CUDA 12 toolkit (docs/ASSET_PIPELINE.md)"
	local free
	mkdir -p "$WORK"
	free="$(df -BG --output=avail "$WORK" | tail -n 1 | tr -dc '0-9')"
	[ "$free" -ge "$MIN_DISK_GB" ] || fail "$WORK has ${free} GB free; the weights and build need ${MIN_DISK_GB} GB"
}

find_conda() {
	# Sets CONDA_BASE, and CONDA_HOW to say which one: a Miniforge in
	# $CONDA_DIRS, else the conda on PATH, else a Miniforge to install.
	local dir found
	for dir in $CONDA_DIRS; do
		if [ -x "$dir/bin/conda" ]; then
			CONDA_BASE="$dir"
			CONDA_HOW="Miniforge at $dir"
			return
		fi
	done
	if found="$(command -v conda)"; then
		# .../bin/conda or .../condabin/conda
		CONDA_BASE="$(dirname "$(dirname "$found")")"
		CONDA_HOW="the conda on PATH, at $CONDA_BASE"
		return
	fi
	CONDA_BASE="$WORK/miniforge3"
	CONDA_HOW="none found (looked in: $CONDA_DIRS, and PATH): installs Miniforge (conda-forge) at $CONDA_BASE"
}

install_conda() {
	if [ ! -x "$CONDA_BASE/bin/conda" ]; then
		curl -fsSL -o /tmp/miniforge.sh "$MINIFORGE_URL"
		bash /tmp/miniforge.sh -b -p "$CONDA_BASE"
	fi
	export PATH="$CONDA_BASE/bin:$PATH"
}

clone() {
	# clone URL COMMIT DIR
	if [ ! -d "$3/.git" ]; then
		git clone --recursive "$1" "$3"
	fi
	git -C "$3" fetch --quiet origin
	git -C "$3" checkout --quiet "$2"
	git -C "$3" submodule update --init --recursive --quiet
}

in_env() {
	# Runs a command with conda set up, without this script's `set -e`, which
	# TRELLIS.2's setup.sh (written to be sourced) does not expect. Since it
	# can't be trusted to fail, every step checks its result afterwards.
	bash -c "set +eu; source '$CONDA_BASE/etc/profile.d/conda.sh'; export CONDA_ALWAYS_YES=true; \
		command -v sudo >/dev/null || sudo() { \"\$@\"; }; $1"
}

check_env() {
	# check_env WHAT PYTHON: fails, naming WHAT, unless PYTHON runs in the env.
	in_env "conda activate $ENV_NAME && python -c '$2'" || fail "$1 did not install; see the output above"
}

install_trellis2() {
	clone "$TRELLIS2_URL" "$TRELLIS2_COMMIT" "$WORK/TRELLIS.2"
	# A new env: what was installed into the old one is gone.
	rm -f "$STATE/extensions" "$STATE/flash_attn" "$STATE/pixal3d"
	in_env "cd '$WORK/TRELLIS.2' && . ./setup.sh --new-env --basic"
	check_env "TRELLIS.2's env" "import torch; assert torch.cuda.is_available(), \"no CUDA\"; print(\"torch\", torch.__version__)"
}

archive_plan() {
	# Sets USE_ARCHIVE (true or false) and EXTENSIONS_HOW.
	USE_ARCHIVE=false
	local sm
	sm="$(gpu_sm)"
	if [ -z "$ARCHIVE" ]; then
		EXTENSIONS_HOW="compiles them (about 45 min; --extensions-archive skips that)"
	elif [ -z "$sm" ]; then
		EXTENSIONS_HOW="unpacks $ARCHIVE (built for sm_$ARCHIVE_SM) into the env's site-packages if the GPU is sm_$ARCHIVE_SM, else compiles them"
	elif [ "$sm" = "$ARCHIVE_SM" ]; then
		USE_ARCHIVE=true
		EXTENSIONS_HOW="unpacks $ARCHIVE (built for sm_$ARCHIVE_SM, as the GPU is) into the env's site-packages"
	else
		EXTENSIONS_HOW="compiles them: $ARCHIVE is built for sm_$ARCHIVE_SM, the GPU is sm_$sm"
	fi
}

compile_extensions() {
	local arch
	arch="$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader | head -n 1 | tr -d ' ')"
	in_env "conda activate $ENV_NAME && cd '$WORK/TRELLIS.2' && . ./setup.sh --nvdiffrast --nvdiffrec --cumesh --o-voxel --flexgemm"
	in_env "conda activate $ENV_NAME && NATTEN_CUDA_ARCH='$arch' NATTEN_N_WORKERS=$(nproc) \
		pip install natten==$NATTEN_VERSION --no-build-isolation"
}

install_extensions() {
	if [ "$USE_ARCHIVE" = true ]; then
		say "unpacking $ARCHIVE ($(sha256sum "$ARCHIVE" | cut -c1-16)...)"
		# zstandard is in the env (TRELLIS.2's --basic), so no zstd needed.
		in_env "conda activate $ENV_NAME && python -c '
import sys, sysconfig, tarfile, zstandard
with open(sys.argv[1], \"rb\") as f, zstandard.ZstdDecompressor().stream_reader(f) as stream:
    with tarfile.open(fileobj=stream, mode=\"r|\") as tar:
        tar.extractall(sysconfig.get_paths()[\"purelib\"])
' '$ARCHIVE'" || fail "could not unpack $ARCHIVE"
		if in_env "conda activate $ENV_NAME && python -c '$EXTENSIONS_IMPORT'"; then
			return
		fi
		say "the archive's extensions do not load; compiling them instead"
	fi
	compile_extensions
	check_env "the extensions ($EXTENSIONS)" "$EXTENSIONS_IMPORT"
}

install_flash_attn() {
	# Prebuilt wheel first; else build it, without build isolation, so the
	# build sees the env's torch.
	in_env "conda activate $ENV_NAME && \
		abi=\$(python -c 'import torch; print(str(torch._C._GLIBCXX_USE_CXX11_ABI).upper())') && \
		{ pip install \"$FLASH_ATTN_WHEELS/flash_attn-$FLASH_ATTN_VERSION+cu12torch2.6cxx11abi\$abi-cp310-cp310-linux_x86_64.whl\" \
		|| MAX_JOBS=4 pip install flash-attn==$FLASH_ATTN_VERSION --no-build-isolation; }"
	check_env "flash-attn" "import flash_attn; print(\"flash_attn\", flash_attn.__version__)"
}

install_pixal3d() {
	clone "$PIXAL3D_URL" "$PIXAL3D_COMMIT" "$WORK/Pixal3D"
	# A copy of its requirements, MoGe pinned and trimesh moved up; the
	# checkout stays as it is.
	local requirements="$WORK/pixal3d-requirements-rpg.txt"
	sed -e "s|^$MOGE_URL\$|$MOGE_URL@$MOGE_COMMIT|" -e "s|^$PIXAL3D_TRIMESH\$|$TRIMESH|" \
		"$WORK/Pixal3D/requirements.txt" >"$requirements"
	grep -qx "$MOGE_URL@$MOGE_COMMIT" "$requirements" && grep -qx "$TRIMESH" "$requirements" \
		|| fail "Pixal3D's requirements.txt no longer asks for \"$MOGE_URL\" and \"$PIXAL3D_TRIMESH\"; update MOGE_COMMIT and TRIMESH in $0"
	in_env "conda activate $ENV_NAME && pip install -r '$requirements' && pip install '$UTILS3D_WHEEL' 'huggingface_hub[cli]' '$EINOPS'"
	check_env "Pixal3D's requirements" "import torch, o_voxel, natten, einops, trimesh, diffusers; from diffusers import ZImagePipeline; assert torch.cuda.is_available(); print(\"environment ok: torch\", torch.__version__, \"diffusers\", diffusers.__version__, \"trimesh\", trimesh.__version__)"
}

find_node() {
	# The directory with node: on PATH, else the newest under /opt/nvm (as
	# vast.ai images have), else nothing.
	local found
	if found="$(command -v node)"; then
		dirname "$found"
		return
	fi
	find /opt/nvm/versions/node -maxdepth 2 -name bin -type d 2>/dev/null | sort -V | tail -n 1 || true
}

install_gltf_transform() {
	local node_bin
	node_bin="$(find_node)"
	if [ -z "$node_bin" ]; then
		say "no Node.js; installing it with conda in $WORK/node"
		in_env "conda create -p '$WORK/node' -c conda-forge nodejs" || fail "could not install Node.js"
		node_bin="$WORK/node/bin"
	fi
	PATH="$node_bin:$PATH" npm install --prefix "$WORK/gltf-transform" "@gltf-transform/cli@$GLTF_TRANSFORM_VERSION"
	mkdir -p "$WORK/bin"
	cat >"$WORK/bin/gltf-transform" <<EOF
#!/bin/sh
# Written by tools/asset_pipeline/setup_instance.sh.
PATH="$node_bin:\$PATH" exec "$WORK/gltf-transform/node_modules/.bin/gltf-transform" "\$@"
EOF
	chmod +x "$WORK/bin/gltf-transform"
	"$WORK/bin/gltf-transform" --version >/dev/null || fail "gltf-transform did not install"
}

download_models() {
	local entry repo revision where exclude args
	for entry in "${MODELS[@]}"; do
		read -r repo revision where exclude <<<"$entry"
		args="'$repo' --revision '$revision'"
		[ "$where" = cache ] || args="$args --local-dir '$where'"
		[ "$exclude" = - ] || args="$args --exclude '$exclude'"
		in_env "conda activate $ENV_NAME && hf download $args" || fail "could not download $repo"
	done
}

write_env_file() {
	cat >"$ENV_FILE" <<EOF
# Written by tools/asset_pipeline/setup_instance.sh: source it in every
# shell on this instance before running the pipeline.
source "$CONDA_BASE/etc/profile.d/conda.sh"
conda activate $ENV_NAME
export PIXAL3D_DIR="$WORK/Pixal3D" PIXAL3D_WEIGHTS="$WORK/weights/Pixal3D"
export GLTF_TRANSFORM="$WORK/bin/gltf-transform"
export RPG_ASSET_DATA="\${RPG_ASSET_DATA:-$WORK/runs}"
EOF
}

if [ -n "$ARCHIVE" ]; then
	ARCHIVE_SM="$(basename "$ARCHIVE" | sed -n 's/.*-sm\([0-9][0-9]*\)\.tar\.zst$/\1/p')"
	[ -n "$ARCHIVE_SM" ] || fail "--extensions-archive $ARCHIVE: its name must end in -smNN.tar.zst, NN the compute capability it was built for (e.g. trellis2-ext-sm89.tar.zst)"
	if [ "$DRY_RUN" = false ]; then
		[ -f "$ARCHIVE" ] || fail "--extensions-archive $ARCHIVE: no such file"
	fi
	ARCHIVE="$(realpath -m "$ARCHIVE")"
fi

if [ "$DRY_RUN" = false ]; then
	check_machine
else
	say "dry run: would check for an NVIDIA GPU with >= ${MIN_VRAM_MB} MB and compute capability 7.x-9.0, nvcc, and ${MIN_DISK_GB} GB free in $WORK"
fi
find_conda
archive_plan
say "== conda: $CONDA_HOW"
if [ "$DRY_RUN" = false ]; then
	install_conda
fi
step trellis2 "$TRELLIS2_COMMIT" \
	"TRELLIS.2 ${TRELLIS2_COMMIT:0:7} and its conda env '$ENV_NAME' (PyTorch 2.6, CUDA 12.4)" install_trellis2
step extensions "$TRELLIS2_COMMIT natten $NATTEN_VERSION" \
	"the compiled extensions ($EXTENSIONS): $EXTENSIONS_HOW" install_extensions
step flash_attn "$FLASH_ATTN_VERSION" \
	"flash-attn $FLASH_ATTN_VERSION (the prebuilt wheel, else built without build isolation)" install_flash_attn
step pixal3d "$PIXAL3D_COMMIT moge $MOGE_COMMIT $TRIMESH $EINOPS" \
	"Pixal3D ${PIXAL3D_COMMIT:0:7}, its requirements (MoGe ${MOGE_COMMIT:0:7}, $TRIMESH; diffusers for Z-Image Turbo), utils3d, $EINOPS" install_pixal3d
step gltf_transform "$GLTF_TRANSFORM_VERSION" \
	"gltf-transform $GLTF_TRANSFORM_VERSION in $WORK/gltf-transform (Node.js from PATH, /opt/nvm or conda)" install_gltf_transform
for entry in "${MODELS[@]}"; do
	read -r repo revision where exclude <<<"$entry"
	say "   model: $repo@${revision:0:7} -> $where$( [ "$exclude" = - ] || echo " (without $exclude)")"
done
step models "${MODELS[*]}" "the models' weights (about 59 GB)" download_models
if [ "$DRY_RUN" = false ]; then
	write_env_file
fi

cat <<EOF

setup_instance.sh: $( [ "$DRY_RUN" = true ] && echo "dry run; nothing installed." || echo "ready.")
Next, on this instance (docs/ASSET_PIPELINE.md):

    source $ENV_FILE
    cd $REPO
    python tools/asset_pipeline/generate_images.py asset_batches/<batch>.json
    # fetch \$RPG_ASSET_DATA/<batch>/ home, cull, send the cull back, then:
    python tools/asset_pipeline/images_to_3d.py asset_batches/<batch>.json
    # and, for a batch with leaf clusters (texture kinds):
    python tools/asset_pipeline/cut_out.py asset_batches/<batch>.json
EOF
