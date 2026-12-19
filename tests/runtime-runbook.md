# Runtime runbook — bench checklist

One page, in order. Print it or keep it on a phone screen: the machine under test
is air-gapped, so you cannot read this while working on it.

Record: ISO hash, host model, stick make/model/serial, date. Without those the
results do not support a claim about any particular image.

---

## 0. Pre-flight (host)

```bash
set iso_dir (nix build --no-link --print-out-paths \
    .#nixosConfigurations.faraday-prod.config.system.build.isoImage)
ls -l $iso_dir/iso/
sha256sum $iso_dir/iso/*.iso        # must equal faraday-iso.sha256
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN
```

- [ ] ISO hash matches `faraday-iso.sha256` **and** the `tests/results/` file
- [ ] target device shows `TRAN=usb` and the expected size
- [ ] the stick holds nothing you want to keep (`dd` erases it)

Never take the image path from `./result` — it is an overwritable symlink, and a
stale one flashes an older image without saying so.

## 1. Flash, then baseline before the first boot

```bash
sudo dd if=$iso_dir/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
sync
sudo ./tests/usb-immutability.sh baseline /dev/sdX
```

- [ ] `sync` ran and returned
- [ ] baseline written, **before the stick has ever been booted**

This order is the whole point: firmware may write the GPT or EFI variables on
first boot. If the baseline is taken after that, test B cannot separate firmware
from a session leak.

## 2. First boot — gates before touching a wallet

Unplug the network cable. Not required by the gates, but it makes
`verify-airgap` mean what it says.

On the production image the gates run automatically before the session starts
and print three lines on the console:

```text
==================================================
  FARADAY SPARROW — pre-flight

  air gap      SEALED       no network drivers, no radios, no network daemons
  boot USB     READ-ONLY    booted from the stick, mounted read-only, no writable overlay
  storage      CLEAN        no other disk visible, no swap, no hibernate

--------------------------------------------------
  READY — starting Sparrow
==================================================
```

- [ ] photograph that block — it is the evidence for all three gates
- [ ] if a line reads `FAILED`, the kiosk refuses to open Sparrow and shows the
      reason; do not sign, power off, and report what the screen said
- [ ] on the development image (which has a terminal) the same gates are
      `./scripts/verify-airgap`, `faraday-verify-media`,
      `faraday-verify-volatile`

Optional, for a tester rather than a normal user: the boot screen can also
print a digest of the medium's ISO region, for comparison with what you measured
after flashing. It reads ~1.3 GiB, so it is opt-in — at the systemd-boot menu
press `e` and add `faraday.verify=1` to the command line:

```text
  USB digest   <sha256>  (1359609856 bytes from /dev/sda1)
```

Compare it with `sudo sha256sum /dev/sda1` on the host. A match says the ISO
region has not changed since you flashed. It does **not** say the image is the
one you hashed — that comparison is yours to make against
`faraday-iso.sha256`, because the reference value cannot live on the stick being
checked.

Note that `usb-immutability.sh baseline` hashes the *whole device*, including the
ESP and GPT, so its value is different from this one. Both are useful: the
digest is comparable to a host measurement of the same region, the baseline is
the before/after comparison for test B.

`VOLATILE-UNSAFE` names the finding; both are worth photographing because the
difference between them (media read-only vs nothing else reachable) is exactly
what the amnesia claim rests on.

`MEDIA-UNSAFE` or a read-write mount of the stick on this boot is itself a
finding: stop, capture the output, and run test B anyway — a changed hash plus a
read-write mount identifies the cause immediately.

## 3. Test A session (test seed only)

Never a real seed, SeedQR, nsec or real-wallet xpub.

```bash
faraday-session-report | tee /tmp/session-A.txt
```

- [ ] photograph or transcribe `/tmp/session-A.txt` (see evidence rules)
- [ ] every path it lists is RAM-backed: `/`, `/nix/.rw-store`, `/nix/store`,
      `/tmp`, `/run`, or the session home — nothing on the stick
- [ ] import the TEST seed, pair, sign one PSBT, export it
- [ ] confirm signing worked **before** shutting down; a session that ends
      without a signature tests less than you think

## 4. Teardown

Kiosk poweroff (`$mod+Shift+p`) — not a yank, not a reset. The teardown is
under test.

- [ ] watch the console for `FARADAY: TEARDOWN-COMPLETE`
      (`TEARDOWN-INCOMPLETE` is a finding — capture the whole log)
- [ ] wait for power off; do not pull the stick early

## 5. Pull the stick, verify immutability (host)

```bash
sudo ./tests/usb-immutability.sh verify /dev/sdX
```

- [ ] `PASS — the stick is byte-identical to its baseline`

If it fails, the report names the changed 16 MiB chunk and its partition:
inside ISO 9660/ESP = a filesystem write (blocker); outside every partition in
the first or last MiB = firmware wrote the GPT (re-take the baseline before the
next boot); many chunks = the stick was reflashed, comparison void.

## 6. Second boot — statelessness

- [ ] Sparrow opens with no wallet and no wallet list
- [ ] `faraday-session-report` shows a fresh session, no `.sparrow` from session A
- [ ] `ls -la ~` shows no wallet file and no session-A artefacts
- [ ] the test seed restores the wallet and signs again

A wallet present without re-import, or files older than this boot, means the
session state survived — that is the finding test A exists to produce.

## 7. Back to the regular OS

- [ ] the machine is **powered off**, not rebooted, before unplugging the stick
- [ ] stick removed while the machine is off
- [ ] then boot the regular OS

Shut down rather than reboot: a reset does not clear memory, so power-off is the
step that ends the session's residency.

---

## Evidence rules (these are constraints, not preferences)

- **Do not copy anything to the stick, a disk, or a network share.** Any write
  invalidates test B and turns evidence collection into the defect under test.
- The console is write-only to you: photograph it or transcribe by hand.
- Capture in this order, because the first boot's screen is unrecoverable:
  `verify-airgap` → `faraday-verify-media` → `faraday-session-report` →
  teardown line.
- Photograph the host's `usb-immutability.sh verify` output too; the terminal
  scrollback is not the record.

## Where the results go

`tests/results/<date>-test{B,A}-<iso sha12>.md`, committed with the patch that
follows, and summarised in `SECURITY_AUDIT.md`. Until that file exists, the
runtime gates are open and `README.md` says so — keep it that way rather than
promoting an untested claim.
