#!/usr/bin/env bash
# Faraday Sparrow — boot the release ISO in QEMU.
#
# For exercising the boot gates, the pre-flight verdict block, the session and
# statelessness without touching hardware.
#
# Usage:
#   ./tests/qemu-run.sh                 # ISO attached as a USB stick (default)
#   ./tests/qemu-run.sh --mode iso      # attached as a CD-ROM instead
#   ./tests/qemu-run.sh --negative      # also attach an extra disk + NIC
#   ./tests/qemu-run.sh --memory 8192
#   ./tests/qemu-run.sh --uefi       # UEFI firmware, as a laptop has: mounts efivarfs
#
# What this can show:
#   * the three pre-flight lines and the fail-closed path
#   * the session, teardown, and test A (statelessness across a reboot)
#   * that the ISO it boots is the one recorded in faraday-iso.sha256
#
# What it cannot show — do not let a green QEMU run imply otherwise:
#   * USB immutability (test B). The image is attached read-only and QEMU's
#     firmware is not a laptop's; firmware writes to the GPT are untested.
#   * anything about DRAM residency or cold-boot behaviour.
#   * the real camera path (the ISO expects a USB webcam).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root" || exit 2

mode=usb
negative=0
uefi=0
memory=4096

while [ $# -gt 0 ]; do
  case "$1" in
    --mode) mode=${2:-}; shift 2 ;;
    --mode=*) mode=${1#*=}; shift ;;
    --negative) negative=1; shift ;;
    --uefi) uefi=1; shift ;;
    --memory) memory=${2:-}; shift 2 ;;
    --memory=*) memory=${1#*=}; shift ;;
    -h | --help) sed -n '2,26p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

case "$mode" in
  usb | iso) ;;
  *) echo "--mode must be usb or iso" >&2; exit 2 ;;
esac
if [ "$mode" = iso ]; then
  echo "--mode iso cannot boot: this image stages no SATA driver, on purpose,"
  echo "so internal disks stay invisible. Use the default USB mode."
  exit 2
fi

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
  echo "qemu-system-x86_64 not found.  nix shell nixpkgs#qemu" >&2
  exit 2
}

# --- the image, and its hash ------------------------------------------------
iso=$(ls result/iso/*.iso 2>/dev/null | head -n1 || true)
if [ -z "$iso" ]; then
  iso_dir=$(nix build --no-link --print-out-paths \
    .#nixosConfigurations.faraday-prod.config.system.build.isoImage 2>/dev/null | tail -n1 || true)
  [ -n "$iso_dir" ] && iso=$(ls "$iso_dir"/iso/*.iso 2>/dev/null | head -n1 || true)
fi
[ -n "$iso" ] || { echo "no ISO found; build one or run the release harness" >&2; exit 2; }

actual=$(sha256sum "$iso" | cut -d' ' -f1)
recorded=$(grep -oE '^[0-9a-f]{64}' faraday-iso.sha256 2>/dev/null | head -n1 || true)

echo "== ISO:      $iso"
echo "== SHA-256:  $actual"
if [ -n "$recorded" ]; then
  if [ "$actual" = "$recorded" ]; then
    echo "== recorded: matches faraday-iso.sha256"
  else
    echo "== recorded: DOES NOT MATCH faraday-iso.sha256 ($recorded)" >&2
    echo "   This is not the checked image. Testing it tells you nothing about" >&2
    echo "   the release; re-run the harness first." >&2
    exit 1
  fi
fi

# --- accelerators -----------------------------------------------------------
accel=()
if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
  accel=(-enable-kvm -cpu host)
else
  echo "== warning: /dev/kvm not available; falling back to TCG (slow boot)" >&2
  accel=(-cpu max)
fi

# --- machine ----------------------------------------------------------------
args=(
  -m "$memory"
  -smp 2
  "${accel[@]}"
  -M q35
  # EHCI as well as xHCI: SeaBIOS can boot a USB stick through EHCI, and the
  # image's initrd carries ehci_pci and xhci_pci, so both paths work.
  -device qemu-xhci
  -device usb-ehci,id=ehci
  -display gtk
  -nic none
)

if [ "$uefi" = 1 ]; then
  # UEFI, because that is what a laptop's firmware is. It also changes what the
  # storage gate sees: systemd mounts efivarfs at /sys/firmware/efi/efivars on
  # UEFI, and not at all under SeaBIOS. A gate that only ever passed here was
  # never exercised against the thing it exists to catch.
  ovmf=${OVMF_DIR:-$(nix eval --raw nixpkgs#OVMF.fd 2>/dev/null || true)}
  if [ -z "$ovmf" ] || [ ! -f "$ovmf/FV/OVMF_CODE.fd" ]; then
    echo "--uefi needs the OVMF firmware." >&2
    echo "  run inside: nix shell nixpkgs#qemu nixpkgs#OVMF" >&2
    echo "  or set OVMF_DIR to a directory containing FV/OVMF_CODE.fd" >&2
    exit 2
  fi
  vars=$(mktemp /tmp/faraday-OVMF_VARS-XXXXXX.fd)
  cp "$ovmf/FV/OVMF_VARS.fd" "$vars" 2>/dev/null \
    || cp "$ovmf/FV/OVMF_VARS.secboot.fd" "$vars" \
    || { echo "no OVMF_VARS in $ovmf/FV" >&2; exit 2; }
  echo "== UEFI: code $ovmf/FV/OVMF_CODE.fd, scratch NVRAM $vars"
  args+=(
    -drive "if=pflash,format=raw,readonly=on,file=$ovmf/FV/OVMF_CODE.fd"
    -drive "if=pflash,format=raw,file=$vars"
  )
fi

case "$mode" in
  usb)
    # Boots the way the stick does: as a USB mass-storage device, read-only.
    args+=(
      -drive "if=none,id=isousb,file=$iso,format=raw,readonly=on,media=disk"
      -device usb-storage,bus=ehci.0,drive=isousb,bootindex=1
    )
    ;;
  iso)
    args+=(-cdrom "$iso" -boot order=d)
    ;;
esac

if [ "$negative" = 1 ]; then
  # Trip the storage gate if the kernel can see a second disk, and give the air
  # gap something to refuse. Whether the disk appears depends on whether
  # virtio_blk is in the image; either answer is informative.
  scratch=$(mktemp -u /tmp/faraday-scratch-XXXX.qcow2)
  qemu-img create -q -f qcow2 "$scratch" 2G
  echo "== negative control: extra virtio disk ($scratch) and an e1000 NIC"
  args+=(
    -drive "if=virtio,file=$scratch,format=qcow2"
    -device e1000
  )
fi

serial_log="/tmp/faraday-serial-$(date -u +%Y%m%dT%H%M%SZ).log"
args+=(-serial "file:$serial_log")

echo "== booting (mode=$mode, memory=${memory}M)"
echo "== serial console captured to: $serial_log"
echo "   To include the kernel and pre-flight output there, add this at the"
echo "   boot menu (press 'e' on the entry):"
echo "     console=ttyS0,115200"
echo "   The pre-flight block is mirrored to the serial line only when the"
echo "   kernel is using ttyS0 as a console, because a write to a port that"
echo "   is not a console can block. Add console=ttyS0,115200 at the boot"
echo "   menu (press e on the entry) to capture the verdict in that file."

exec qemu-system-x86_64 "${args[@]}" "$@"
