#!/bin/sh
# The machine checks of a freshly rented GPU instance (#86), run on it before
# any setup: the GPU is the one rented (offers can disagree with what is
# attached) with enough VRAM and a compute capability PyTorch 2.6 on CUDA
# 12.4 supports, nvcc is there, the disk has room, and the memory is sound
# (memcheck.sh, next to this script). docs/ASSET_PIPELINE.md is the runbook.
#
#     instance_check.sh --gpu MODEL [--min-vram-mb MB] [--min-disk-gb GB] [--dir DIR]
#                       [--memcheck-mb MB] [--memcheck-rounds N]
#
# MODEL is the model part of the GPU's name, as vast_session.py rented it
# (4090, L40S, A6000, A100, H100); nvidia-smi's name must contain it. Exits
# 0 when every check passes; else 1, after naming each failure.
# vast_session.py up copies both scripts to the instance and runs this one.
here="$(cd "$(dirname "$0")" && pwd)"
gpu=""
min_vram=23000
min_disk=150
dir=/workspace
mem_mb=3072
mem_rounds=5
while [ $# -gt 0 ]; do
	case "$1" in
		--gpu) gpu="$2"; shift ;;
		--min-vram-mb) min_vram="$2"; shift ;;
		--min-disk-gb) min_disk="$2"; shift ;;
		--dir) dir="$2"; shift ;;
		--memcheck-mb) mem_mb="$2"; shift ;;
		--memcheck-rounds) mem_rounds="$2"; shift ;;
		*) echo "usage: instance_check.sh --gpu MODEL [--min-vram-mb MB] [--min-disk-gb GB] [--dir DIR]" >&2; exit 2 ;;
	esac
	shift
done
[ -n "$gpu" ] || { echo "instance_check.sh: --gpu MODEL is required" >&2; exit 2; }

failed=0
bad() { echo "check: FAILED: $*"; failed=1; }
ok() { echo "check: ok: $*"; }

if command -v nvidia-smi >/dev/null; then
	name="$(nvidia-smi --query-gpu=name --format=csv,noheader | head -n 1)"
	vram="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n 1 | tr -dc '0-9')"
	cap="$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader | head -n 1 | tr -d ' ')"
	if printf '%s' "$name" | grep -qi -- "$gpu"; then
		ok "GPU $name (rented as $gpu)"
	else
		bad "the GPU is \"$name\", not the $gpu that was rented"
	fi
	if [ "${vram:-0}" -ge "$min_vram" ]; then
		ok "${vram} MB of VRAM"
	else
		bad "${vram:-no} MB of VRAM; at least $min_vram MB needed"
	fi
	case "$cap" in
		7.*|8.*|9.0) ok "compute capability $cap" ;;
		*) bad "compute capability ${cap:-unknown}; PyTorch 2.6 on CUDA 12.4 needs 7.x to 9.0" ;;
	esac
else
	bad "no nvidia-smi: no NVIDIA GPU"
fi

if command -v nvcc >/dev/null; then
	ok "nvcc: $(nvcc --version | sed -n 's/.*release \([0-9.]*\).*/\1/p' | head -n 1)"
else
	bad "no nvcc: the image has no CUDA toolkit"
fi

[ -d "$dir" ] || dir=/
free="$(df -BG --output=avail "$dir" | tail -n 1 | tr -dc '0-9')"
if [ "${free:-0}" -ge "$min_disk" ]; then
	ok "${free} GB free in $dir"
else
	bad "${free:-no} GB free in $dir; at least $min_disk GB needed"
fi

if [ "$failed" = 0 ]; then
	if sh "$here/memcheck.sh" "$mem_mb" "$mem_rounds" "$dir" 2>&1; then
		ok "memory"
	else
		bad "memory: the same data hashed differently"
	fi
else
	echo "check: memory check skipped: the machine already failed"
fi

if [ "$failed" = 0 ]; then
	echo "check: PASSED"
else
	echo "check: this machine is not fit for the pipeline"
fi
exit "$failed"
