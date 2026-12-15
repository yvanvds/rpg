#!/bin/sh
# The memory integrity check of a rented GPU instance (#86): writes SIZE_MB
# of random data to a file in DIR, hashes it ROUNDS times and fails unless
# every hash is the same. The first read may come from disk; the rest come
# from the page cache, so they read the same bytes from memory again and
# again. On the first paid run, a host with faulty memory gave two different
# sums for the same 3 GB, and its compiler crashed at random.
#
#     memcheck.sh [SIZE_MB] [ROUNDS] [DIR]
#
# Defaults: 3072 MB, 5 rounds, /workspace (else /tmp). Exits 0 when the
# hashes all match, 1 when they don't or the check could not run.
# vast_session.py up runs it (through instance_check.sh) before any setup.
size_mb="${1:-3072}"
rounds="${2:-5}"
dir="${3:-/workspace}"
[ -d "$dir" ] || dir=/tmp
file="$dir/rpg-memcheck.bin"
trap 'rm -f "$file"' EXIT INT TERM

if [ "$rounds" -lt 2 ]; then
	echo "memcheck: ROUNDS must be at least 2" >&2
	exit 1
fi
if ! head -c "${size_mb}M" /dev/urandom >"$file"; then
	echo "memcheck: FAILED: could not write ${size_mb} MB to $file" >&2
	exit 1
fi
first=""
differ=0
i=1
while [ "$i" -le "$rounds" ]; do
	sum="$(md5sum <"$file" | cut -d ' ' -f 1)"
	echo "memcheck: round $i of $rounds: $sum"
	if [ -z "$sum" ]; then
		echo "memcheck: FAILED: md5sum gave no hash" >&2
		exit 1
	fi
	if [ -z "$first" ]; then
		first="$sum"
	elif [ "$sum" != "$first" ]; then
		differ=$((differ + 1))
	fi
	i=$((i + 1))
done
if [ "$differ" -gt 0 ]; then
	echo "memcheck: FAILED: the same ${size_mb} MB hashed differently in $differ of $rounds rounds: faulty memory" >&2
	exit 1
fi
echo "memcheck: ok: ${size_mb} MB hashed the same $rounds times"
