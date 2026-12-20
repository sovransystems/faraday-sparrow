# Tests

Three properties, three tests. Do not collapse them into one "amnesia test":
a stateless session, an immutable stick, and reduced memory residue are
different claims and fail in different ways.

> **Never use real seed words, SeedQR images, private keys, or real-wallet
> xpubs in any of these tests.** Create a throwaway wallet (e.g. 12 words
> generated offline for the test) and discard it afterwards.

Run all of these against the **exact ISO hash** you intend to release, and
record the hash, hardware, and date with the results.

`tests/runtime-runbook.md` is the printable bench checklist for the runtime
half — pre-flight hash/device guards, the flash-then-baseline order, and the
evidence rules for a machine that cannot hand you a log file.

## Booting the image in QEMU

Before touching hardware, the gates, the pre-flight block and statelessness can
all be exercised in a VM:

```bash
./tests/qemu-run.sh              # ISO attached as a USB stick (read-only)
./tests/qemu-run.sh --mode iso   # attached as a CD-ROM, if USB boot is awkward
./tests/qemu-run.sh --negative   # plus an extra disk and an e1000 NIC
```

The script refuses to boot an ISO whose hash does not match
`faraday-iso.sha256`, so a green run cannot accidentally describe a different
image. `--mode usb` is the interesting one: the medium is attached the way the
stick is (USB mass storage, read-only), which is what makes the `boot USB` line
meaningful.

`--negative` is the control. It attaches a second disk and a NIC: if the kernel
can see that disk, the `storage` gate must go `FAILED` and the kiosk must refuse
to open Sparrow. If it stays `CLEAN` with a disk attached, either the disk is
invisible to the kernel (good) or the gate is not looking (bad) — check
`/run/faraday/storage.log` inside the guest to see which.

QEMU **does** exercise the boot gates, the kiosk session, the wallet opening and
the shutdown teardown — everything that is a process. What it cannot tell you:
test B (USB immutability), firmware behaviour, DRAM residency, or the camera path.
Keep those on hardware.

A green pre-flight is not evidence the product runs. The production image once
passed all three gates on an image whose session could not start at all, because
the gates were evaluated long before anything tried to open a window. Always boot
the image and confirm the wallet appears.

### Getting logs out of the guest

The guest has no terminal to fetch a log from and the QEMU window cannot be
copied from. Two ways:

- **serial capture (default in `qemu-run.sh`)** — the pre-flight block is
  mirrored to `/dev/ttyS0`, and the runner writes that to
  `/tmp/faraday-serial-*.log` on the host. Add `console=ttyS0,115200` at the
  boot menu to capture kernel and systemd output there too.
- **screen dump** — `Ctrl+Alt+2` for the QEMU monitor, `screendump /tmp/x.ppm`,
  `Ctrl+Alt+1` back. Convert to PNG and read it. Works with no guest changes at
  all, which makes it the fallback when everything else fails.

Host-side work comes first and is automated:

```bash
./tests/run-release-checks.sh faraday-prod   # build + kernel/static checks + evidence file
./tests/static-checks.sh faraday-prod        # that harness's profile invariants, on their own
```

`run-release-checks.sh` writes `tests/results/<date>-<config>-<sha>.md` and, on a
fully passing run, rewrites `faraday-iso.sha256`. Commit both together with any
release decision, then continue below with the three runtime tests.

`faraday-iso.sha256` is the authoritative record of the image under test:
`README.md` and `SECURITY_AUDIT.md` quote it, and `static-checks.sh` fails if
they stop agreeing with it. Superseded candidates and their verification notes
live in `tests/results/archive/` — kept for provenance, never flashed.

---

## A. Stateless reboot test

Proves: session B knows nothing about session A.

1. Boot the stick and read the pre-flight block: `network`, `boot media` and
   `storage` must each say `ok`. Those three lines are
   `verify-airgap`, `faraday-verify-media` and `faraday-verify-volatile` run
   automatically before the session starts — the production image has no
   terminal to run them by hand, and a failed gate refuses to open Sparrow.
   The storage gate is what backs `docs/AMNESIA-CLAIM.md`: nothing persistent is
   reachable, mounted, swappable or resumable.
2. Import the **test** seed (SeedQR or words) into Sparrow.
3. Record where Sparrow put its state:
   ```bash
   faraday-session-report | tee /tmp/session-A.txt
   ```
   Everything listed must be under `/`, `/nix/.rw-store`, `/nix/store`,
   `/tmp`, `/run`, or the session home — all RAM-backed.
4. Pair the test coordinator, sign one test PSBT, export the signed PSBT.
5. Power off normally (kiosk: `$mod+Shift+p`, or `systemctl poweroff`).
   Do **not** yank power for this test — the teardown is part of what is
   being tested.
6. Watch the shutdown console log for `FARADAY: TEARDOWN-COMPLETE`.
7. Boot again.
8. Pass criteria:
   - Sparrow starts with no wallet open and no wallet list.
   - `faraday-session-report` shows a fresh session (no `.sparrow` from
     session A).
   - `ls -la ~` shows no wallet file, no `session-A` artefacts.
   - The same test seed restores the wallet and can sign again.

Failure looks like: a wallet present without re-import, files with timestamps
older than this boot, or a teardown log line reading `TEARDOWN-INCOMPLETE`.

---

## B. USB immutability test

Proves: the stick is environment, not storage.

On the host, immediately after flashing and `sync`:

```bash
sudo ./tests/usb-immutability.sh baseline /dev/sdX
```

Then boot that stick, run a full session (import test seed → pair → sign →
power off), unplug, and on the host:

```bash
sudo ./tests/usb-immutability.sh verify /dev/sdX
```

Pass criteria: `PASS — the stick is byte-identical to its baseline`.

A mismatch is a release blocker, and `verify` names the 16 MiB chunk that moved
plus the partition it falls in, so the cause is usually readable off the report:

- **changed outside every partition, first or last MiB** — firmware wrote the GPT
  or EFI variables on first boot. Re-take the baseline *before* the first boot;
  if it still differs across a session, that is the finding.
- **changed inside the ISO 9660 or ESP partition** — a filesystem write, meaning
  something mounted the stick read-write. Check `faraday-verify-media`.
- **many chunks changed at once** — the stick was reflashed or reformatted
  between the two runs, so the comparison is void rather than failed.

Baselines live in `.usb-baseline/` and are gitignored on purpose: they contain
the stick's serial number. Keep them off the repository and out of any issue.

---

## C. Storage and remanence test

Proves: the session had no durable place to write, and says nothing more.

With the **test** seed only:

```bash
# inside the session
faraday-verify-media          # expect FARADAY: MEDIA-OK
swapon --show                 # expect no output
findmnt -rno TARGET,FSTYPE,SOURCE,OPTIONS | grep -v tmpfs
cat /proc/swaps                # header only
lsblk                          # only the boot stick and loop devices (production)
```

Attach a separate, disposable USB disk and confirm it does **not** get mounted
automatically, and that with the production profile there is no terminal,
`sudo`, `nix`, or `mount` path available to the session at all.

Then, after poweroff, mount that separate disk on the host and grep it for
artefacts of the session (Sparrow config, wallet files, journal text). Expect
nothing.

### What this test cannot show

- It cannot show that RAM was erased. Cold-boot residue is a hardware property;
  claiming resistance requires a defined memory-acquisition experiment on the
  exact hardware, with timings and temperatures recorded, and it belongs in a
  separate document. `init_on_free=1` narrows the window; it does not close it.
- It cannot show that a privileged compromise during the session did not copy
  secrets to a device you did not check.
- It cannot show anything about firmware, DMA, or hardware implants.

---

## Recording results

Add a row to `SECURITY_AUDIT.md` for every run: ISO hash, profile, hardware,
tests A/B/C verdicts, and any `WARN` lines from `faraday-verify-media`. A test
that produced warnings is not a pass; it is a pass with an explanation.
