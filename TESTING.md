# Testing

Four kinds of evidence: host-side checks on the build, the boot gates on a running
system, and two runtime tests that need real hardware.

## Host checks

```bash
./tests/run-release-checks.sh faraday-prod
```

This builds the image, runs the kernel configuration, artifact and hardening
checks, the profile invariants, and writes two files: `faraday-iso.sha256` with the
hash, commit and evidence path, and `tests/results/<date>-faraday-prod-<sha>.md`
with everything it observed. Commit both together.

`faraday-iso.sha256` is authoritative. `README.md` and `SECURITY.md` point at it
rather than quoting it, because the hash moves with the image.

## QEMU

The image boots without hardware. `./tests/qemu-run.sh` attaches the ISO as a
read-only USB mass-storage device, captures the serial console to
`/tmp/faraday-serial-*.log`, and refuses to boot an ISO whose hash does not match
`faraday-iso.sha256`. `--mode iso` attaches it as a CD instead; `--negative` adds a
second disk and a NIC so a gate has something to refuse.

QEMU exercises everything that is a process: the boot gates, the kiosk session, the
wallet opening, and the shutdown teardown. Read the verdicts on the window and the
detail in the serial log.

The guest has no terminal and its window cannot be copied from, so evidence leaves
by two routes: the serial file above, and the QEMU monitor — `Ctrl+Alt+2`,
`screendump /tmp/x.ppm`, `Ctrl+Alt+1`, then convert it to PNG.

What QEMU cannot tell you: anything about the stick. Test B, firmware writes, DRAM
residency and the camera path all need hardware.

A green boot screen is not evidence the wallet opens. An earlier build passed all
three gates and could not start a session. Boot the image and look.

## Bench checklist

One page, in order. The machine is air-gapped, so this cannot be open on it.

Record the ISO hash, host model, stick make and model, and the date. Without those,
the results do not support a claim about any particular image.

### 1. Before flashing

```bash
sha256sum result/iso/*.iso      # must equal faraday-iso.sha256
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN
```

Take the image path from the hash-checked file, never from `./result`: it is an
overwritable symlink and a stale one flashes an older image silently.

### 2. Flash, then baseline before the first boot

```bash
sudo dd if=result/iso/*.iso of=/dev/sda bs=4M status=progress conv=fsync
sync
sudo ./tests/usb-immutability.sh baseline /dev/sda
```

The order is the point. Firmware may write the GPT or EFI variables on first boot;
a baseline taken afterwards cannot distinguish that from the thing test B is
looking for.

### 3. First boot

Unplug the network cable — not required by the gates, but it makes `air gap
SEALED` mean what it says. The gates run before the session and print the three
verdicts, then `STARTING — opening the wallet`.

- photograph the whole block; it is the evidence for all three gates
- if a line reads `FAILED`, the reason is printed under it. Do not sign: power off
  and record what the screen said
- if the wallet screen never appears, the watchdog takes the screen back after 60
  seconds and prints the display manager's journal

Optional, for a tester: add `faraday.verify=1` at the boot menu (`e`) and the boot
screen also prints a SHA-256 of the ISO region, to compare with
`sudo sha256sum /dev/sda1` on the host. It says the ISO region is unchanged, not
that the image is the one you hashed — that comparison is yours. Its value differs
from the test-B baseline by design: that one covers the whole device, including the
GPT and ESP.

### 4. Session — test seed only

Never a real seed, SeedQR or wallet xpub.

```bash
faraday-session-report
```

- every path it lists is RAM-backed: `/`, `/nix/store`, `/nix/.rw-store`, `/tmp`,
  `/run`, or the session home. Nothing on the stick
- import the test seed, pair, sign one PSBT, export it. Confirm the signature
  before shutting down; a session that ends unsigned tests less than you think

### 5. Teardown

Power off from the session, not a reset and not a yank.

- watch for `FARADAY: TEARDOWN-COMPLETE`. `TEARDOWN-INCOMPLETE` is a finding:
  capture the whole log
- wait for power off, then unplug

### 6. Verify immutability

```bash
sudo ./tests/usb-immutability.sh verify /dev/sda
```

`PASS — the stick is byte-identical to its baseline`. A failure names the changed
16 MiB chunk: inside a partition means a filesystem write and blocks the release;
in the first or last MiB outside every partition means firmware wrote the GPT, in
which case re-take the baseline before the next boot.

### 7. Second boot

- Sparrow opens with no wallet and no wallet list
- `faraday-session-report` shows a fresh session, no files older than this boot
- the test seed restores the wallet and signs again

A wallet without re-import, or files older than this boot, means state survived.
That is the finding test A exists to produce.

### 8. Afterwards

Power off before unplugging, then boot the regular OS. A reset does not clear
memory; power removal is what ends the session.

## Evidence rules

These are constraints, not preferences.

Do not copy anything to the stick, a disk or a network share. Any write invalidates
test B and turns evidence collection into the defect under test. The console is
write-only: photograph it or transcribe by hand.

Capture in this order, because the first boot's screen is unrecoverable: the
pre-flight block, the session report, the teardown line, then the host's
`usb-immutability.sh verify` output.

Results go in `tests/results/<date>-test{A,B}-<iso sha12>.md`, committed with the
run that produced them. Until that file exists the runtime gates are open, and
`README.md` says so.
