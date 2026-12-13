#!/usr/bin/env bash
# Prepares a fresh rented GPU instance (vast.ai) for the AI asset pipeline;
# docs/ASSET_PIPELINE.md is the runbook.
#
#     tools/asset_pipeline/setup_instance.sh [--dry-run]
#
# Run it on the instance, from a clone of this repo. It checks the GPU, the
# CUDA toolkit and the disk; installs TRELLIS.2's environment (the conda env
# "trellis2": PyTorch 2.6 on CUDA 12.4 and its compiled extensions), then
# Pixal3D into it, which also brings the diffusers version Z-Image Turbo
# needs; and downloads every model's weights, each pinned to the revision the
# pipeline was written against. It takes no keys: every weight it fetches is
# public and ungated. It never fetches RMBG-2.0 or MoGe-2, whose licences are
# non-commercial (docs/DESIGN.md, "AI pipeline licences").
#
# --dry-run checks nothing and installs nothing: it prints the plan.
#
# Afterwards: conda activate trellis2, then the commands it prints.
set -euo pipefail

WORK="${WORK:-/workspace}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_NAME="trellis2"
MIN_VRAM_MB=23000
MIN_DISK_GB=120

# Pinned versions (read on 2026-12-13 for #42).
TRELLIS2_URL="https://github.com/microsoft/TRELLIS.2.git"
TRELLIS2_COMMIT="75fbf0183001ed9876c8dbb35de6b68552ee08bd"
PIXAL3D_URL="https://github.com/TencentARC/Pixal3D.git"
PIXAL3D_COMMIT="f7cf38429b0bd264f1995f0f8743a88b1c728b94"
UTILS3D_WHEEL="https://github.com/LDYang694/Storages/releases/download/20260430/utils3d-0.0.2-py3-none-any.whl"
NATTEN_VERSION="0.21.0"
# Hugging Face models: repo, revision, where to put it ("cache" for the
# Hugging Face cache, where from_pretrained() finds it by name), and files to
# leave out ("-" for none): Z-Image Turbo's showcase images, and Pixal3D's
# multi-view weights, which the pipeline does not use. About 35 GB in all.
MODELS=(
	"Tongyi-MAI/Z-Image-Turbo f332072aa78be7aecdf3ee76d5c247082da564a6 cache assets/*"
	"TencentARC/Pixal3D b0cb2e1b794cab9aa0ac38a95d794a4d9337437f $WORK/weights/Pixal3D *_mv.*"
	"ZhengPeng7/BiRefNet e2bf8e4460fc8fa32bba5ea4d94b3233d367b0e4 cache -"
	"camenduru/dinov3-vitl16-pretrain-lvd1689m 3c276edd87d6f6e569ff0c4400e086807d0f3881 cache -"
)

DRY_RUN=false
case "${1:-}" in
	--dry-run) DRY_RUN=true ;;
	"") ;;
	*) echo "usage: tools/asset_pipeline/setup_instance.sh [--dry-run]" >&2; exit 2 ;;
esac

say() { echo "setup_instance.sh: $*"; }
fail() { echo "setup_instance.sh: $*" >&2; exit 1; }
step() {
	# step DESCRIPTION COMMAND...: prints it; runs it unless --dry-run.
	local what="$1"
	shift
	say "== $what"
	if [ "$DRY_RUN" = true ]; then
		echo "    $*"
	else
		"$@"
	fi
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
	command -v nvcc >/dev/null || fail "no nvcc: pick an image with the CUDA 12.4 toolkit (a -devel image; docs/ASSET_PIPELINE.md)"
	local free
	mkdir -p "$WORK"
	free="$(df -BG --output=avail "$WORK" | tail -n 1 | tr -dc '0-9')"
	[ "$free" -ge "$MIN_DISK_GB" ] || fail "$WORK has ${free} GB free; the weights and build need ${MIN_DISK_GB} GB"
}

install_conda() {
	if command -v conda >/dev/null; then
		return
	fi
	export PATH="$WORK/miniconda/bin:$PATH"
	if command -v conda >/dev/null; then
		return
	fi
	curl -fsSL -o /tmp/miniconda.sh https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh
	bash /tmp/miniconda.sh -b -p "$WORK/miniconda"
	"$WORK/miniconda/bin/conda" init bash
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
	# Runs a command in the conda env, without this script's `set -e`, which
	# TRELLIS.2's setup.sh (written to be sourced) does not expect.
	bash -c "set +eu; source \"\$(conda info --base)/etc/profile.d/conda.sh\"; export CONDA_ALWAYS_YES=true; \
		command -v sudo >/dev/null || sudo() { \"\$@\"; }; $1"
}

install_trellis2() {
	clone "$TRELLIS2_URL" "$TRELLIS2_COMMIT" "$WORK/TRELLIS.2"
	in_env "cd '$WORK/TRELLIS.2' && . ./setup.sh --new-env --basic --flash-attn --nvdiffrast --nvdiffrec --cumesh --o-voxel --flexgemm"
}

install_pixal3d() {
	clone "$PIXAL3D_URL" "$PIXAL3D_COMMIT" "$WORK/Pixal3D"
	local arch
	arch="$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader | head -n 1 | tr -d ' ')"
	in_env "conda activate $ENV_NAME && cd '$WORK/Pixal3D' && pip install -r requirements.txt \
		&& NATTEN_CUDA_ARCH='$arch' NATTEN_N_WORKERS=$(nproc) pip install natten==$NATTEN_VERSION --no-build-isolation \
		&& pip install '$UTILS3D_WHEEL' 'huggingface_hub[cli]'"
	in_env "conda activate $ENV_NAME && python -c 'import torch, o_voxel, natten, diffusers; from diffusers import ZImagePipeline; assert torch.cuda.is_available(); print(\"environment ok: torch\", torch.__version__, \"diffusers\", diffusers.__version__)'"
}

download_models() {
	local entry repo revision where exclude args
	for entry in "${MODELS[@]}"; do
		read -r repo revision where exclude <<<"$entry"
		args="'$repo' --revision '$revision'"
		[ "$where" = cache ] || args="$args --local-dir '$where'"
		[ "$exclude" = - ] || args="$args --exclude '$exclude'"
		in_env "conda activate $ENV_NAME && hf download $args"
	done
}

if [ "$DRY_RUN" = false ]; then
	check_machine
else
	say "dry run: would check for an NVIDIA GPU with >= ${MIN_VRAM_MB} MB and compute capability 7.x-9.0, nvcc, and ${MIN_DISK_GB} GB free in $WORK"
fi
step "conda (Miniconda in $WORK/miniconda, if there is no conda)" install_conda
step "TRELLIS.2 $TRELLIS2_COMMIT and its conda env '$ENV_NAME' (compiles CUDA extensions; the slow step)" install_trellis2
step "Pixal3D $PIXAL3D_COMMIT, its requirements (with diffusers for Z-Image Turbo), natten $NATTEN_VERSION, utils3d" install_pixal3d
for entry in "${MODELS[@]}"; do
	read -r repo revision where exclude <<<"$entry"
	say "   model: $repo@${revision:0:7} -> $where$( [ "$exclude" = - ] || echo " (without $exclude)")"
done
step "the models' weights (about 35 GB)" download_models

cat <<EOF

setup_instance.sh: $( [ "$DRY_RUN" = true ] && echo "dry run; nothing installed." || echo "ready.")
Next, on this instance (docs/ASSET_PIPELINE.md):

    conda activate $ENV_NAME
    cd $REPO
    export PIXAL3D_DIR=$WORK/Pixal3D PIXAL3D_WEIGHTS=$WORK/weights/Pixal3D
    python tools/asset_pipeline/generate_images.py asset_batches/<batch>.json --out $WORK/runs
    # fetch $WORK/runs/<batch>/ home, cull, send the cull back, then:
    python tools/asset_pipeline/images_to_3d.py asset_batches/<batch>.json --out $WORK/runs
EOF
