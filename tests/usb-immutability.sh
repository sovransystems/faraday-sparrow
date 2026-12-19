#!/usr/bin/env bash
# Faraday Sparrow — host-side USB immutability test (plan layer 6B).
#
# Takes a byte-level baseline of a signer stick, then compares after a full
# boot / import / sign / shutdown cycle. Any difference is a finding: the stick
# is supposed to be installation media, not storage.
#
# Usage (root required to read the block device):
#   sudo ./tests/usb-immutability.sh baseline /dev/sdX
#   ...boot, run the session, power off normally, unplug...
#   sudo ./tests/usb-immutability.sh verify   /dev/sdX
#
# Exit status: 0 identical, 1 changed or usage error.
#
# Notes:
#   * run `baseline` immediately after writing the ISO and running `sync`
#   * the whole device is hashed, including ISO 9660, the EFI system partition,
#     the GPT and any reserved area, so firmware writes are caught too
#   * `verify` reports WHICH 16 MiB chunk changed and which partition it falls
#     in. That is the difference between "the session wrote to the stick" and
#     "the firmware touched the GPT on first boot" — a finding either way, but
#     not the same finding
#   * a difference does not by itself prove the session wrote secrets, but it
#     does disprove "the stick is read-only"; treat it as a release blocker
#   * it cannot detect writes that were reverted byte-for-byte
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
state_dir="$root/.usb-baseline"
chunk_bytes=$((16 * 1024 * 1024))

die() { echo "usb-immutability: $*" >&2; exit 1; }
note() { echo "usb-immutability: $*"; }

mode=${1:-}
dev=${2:-}

case "$mode" in
  baseline | verify) ;;
  *) die "usage: $0 {baseline|verify} /dev/sdX" ;;
esac
[ -n "$dev" ] || die "usage: $0 {baseline|verify} /dev/sdX"
[ -b "$dev" ] || die "$dev is not a block device"
[ "$(id -u)" -eq 0 ] || die "run as root (needed to read the block device)"
command -v python3 >/dev/null 2>&1 || die "python3 is required"

dev=$(readlink -f "$dev")
name=$(basename "$dev")

# Refuse partitions: a whole-disk baseline is the point.
if [ -e "/sys/class/block/$name/partition" ]; then
  die "$dev is a partition; pass the whole disk (e.g. /dev/sda, not /dev/sda1)"
fi

if grep -q "^${dev}[0-9]" /proc/mounts || grep -q "^${dev} " /proc/mounts; then
  die "$dev has mounted partitions; unmount it first"
fi

size=$(blockdev --getsize64 "$dev")
serial=$(cat "/sys/block/$name/device/serial" 2>/dev/null || echo unknown)
manifest="$state_dir/${name}-${serial//\//_}.txt"

# One pass over the device: per-chunk hashes for localisation plus a running
# whole-device hash, so the chunk manifest costs no extra reads.
fingerprint() {
  note "hashing $dev ($((size / 1024 / 1024)) MiB) — this reads the whole device" >&2
  python3 - "$dev" "$chunk_bytes" <<'PY'
import hashlib, sys

dev, chunk = sys.argv[1], int(sys.argv[2])
whole = hashlib.sha256()
offset = 0
with open(dev, "rb", buffering=0) as f:
    while True:
        buf = f.read(chunk)
        if not buf:
            break
        whole.update(buf)
        print(f"chunk {offset} {len(buf)} {hashlib.sha256(buf).hexdigest()}")
        offset += len(buf)
print(f"total {offset} {whole.hexdigest()}")
PY
  printf 'sfdisk_sha256=%s\n' "$(sfdisk --dump "$dev" 2>/dev/null | sha256sum | cut -d' ' -f1 || echo none)"
  printf 'blkid_sha256=%s\n' "$(blkid "$dev" 2>/dev/null | sha256sum | cut -d' ' -f1 || echo none)"
}

# Explain a difference: which chunks moved, and what lives there. The whole
# point of this test is to distinguish a session write from a firmware write on
# first boot, and that distinction is a partition map lookup.
report_changes() {
  python3 - "$1" "$2" "$dev" "$chunk_bytes" <<'PY'
import json, subprocess, sys

base, cur, dev, chunk = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])


def chunks(path):
    out = {}
    for line in open(path):
        if line.startswith("chunk "):
            _, off, length, digest = line.split()
            out[int(off)] = digest
    return out


b, c = chunks(base), chunks(cur)
offsets = sorted(set(b) & set(c))
differing = [o for o in offsets if b[o] != c[o]]

print(f"differing chunks: {len(differing)} of {len(offsets)} compared "
      f"({chunk // 1024 // 1024} MiB each)")

# Partition map, if sfdisk can read one.
spans = []
try:
    table = json.loads(subprocess.run(["sfdisk", "--json", dev],
                                      capture_output=True, text=True).stdout or "{}")
    ss = table.get("partitiontable", {}).get("sectorsize", 512)
    for p in table.get("partitiontable", {}).get("partitions", []):
        start = int(p.get("start", 0)) * ss
        length = int(p.get("size", 0)) * ss
        node = p.get("node", "?")
        label = (p.get("name") or "").strip()
        spans.append((start, start + length, f"{node} '{label}'" if label else node))
except Exception:
    pass


def where(offset):
    for start, end, label in spans:
        if start <= offset < end:
            return label
    if not spans:
        return "no partition table readable"
    return "outside every partition — GPT / boot area / reserved sectors"


for off in differing[:12]:
    print(f"  offset {off} (0x{off:x}, {off / 1024 / 1024:.1f} MiB) -> {where(off)}")
if len(differing) > 12:
    print(f"  ... and {len(differing) - 12} more")
PY
}

case "$mode" in
  baseline)
    mkdir -p "$state_dir"
    {
      echo "# Faraday Sparrow USB baseline"
      echo "# device: $dev"
      echo "# serial: $serial"
      echo "# taken:  $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      printf 'device_size=%s\n' "$size"
      fingerprint
    } >"$manifest"
    note "baseline written to $manifest"
    note "boot the stick, complete a signing session with a TEST SEED, power off"
    note "fully, then re-run: $0 verify $dev"
    ;;

  verify)
    [ -r "$manifest" ] || die "no baseline for $dev (expected $manifest); run 'baseline' first"

    base_size=$(grep '^device_size=' "$manifest" | cut -d= -f2)
    if [ "$base_size" != "$size" ]; then
      note "FAIL — device size changed: $base_size -> $size bytes"
      note "the stick was reflashed or is not the stick the baseline was taken on"
      exit 1
    fi

    current=$(mktemp)
    fingerprint >"$current"

    if diff -u <(grep -v '^#' "$manifest") "$current" >/dev/null 2>&1; then
      note "PASS — the stick is byte-identical to its baseline"
      note "claim supported: the boot medium absorbed no writes across a full"
      note "session (see tests/results/ for the evidence file to attach)"
      rm -f "$current"
      exit 0
    fi

    echo "--- what changed" >&2
    report_changes "$manifest" "$current" >&2
    rm -f "$current"
    echo >&2
    note "FAIL — the signer modified the boot medium"
    note "record this as a release blocker; the region above narrows the cause:"
    note "  * changed inside the ISO 9660 / ESP partition -> a filesystem write,"
    note "    i.e. something mounted the stick read-write (check faraday-verify-media)"
    note "  * changed outside every partition, first or last MiB -> firmware wrote"
    note "    the GPT or EFI variables on first boot; re-take the baseline BEFORE"
    note "    the first boot to separate that from a session leak"
    note "  * many chunks changed at once -> the stick was reformatted or reflashed"
    exit 1
    ;;
esac
