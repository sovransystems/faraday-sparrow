# Testing

## Host checks

```bash
./tests/run-release-checks.sh faraday-prod
```

Builds the image, runs kernel configuration, artifact and hardening checks and the
profile invariants, writes `faraday-iso.sha256` (hash, commit, evidence path) and
`tests/results/<date>-faraday-prod-<sha>.md`. Commit both.

## QEMU

```bash
./tests/qemu-run.sh
```

Attaches the ISO as read-only USB mass storage, captures the serial console to
`/tmp/faraday-serial-*.log`, refuses an ISO whose hash differs from
`faraday-iso.sha256`. The image carries no SATA driver, so it boots from USB only;
`--mode iso` is refused rather than left to hang at "no bootable device".
`--negative` adds a disk and a NIC.

Testable: boot gates, kiosk session, wallet opening, shutdown teardown.
Not testable: the stick, firmware writes, DRAM residency, the camera.

Screen capture: `Ctrl+Alt+2`, `screendump /tmp/x.ppm`, `Ctrl+Alt+1`.

The boot gates do not check that the session starts. Confirm the wallet opens.

## Bench

Record ISO hash, host model, stick make and model, date.

**1. Before flashing**

```bash
sha256sum result/iso/*.iso      # must equal faraday-iso.sha256
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN
```

Use the hash-checked path, not `./result`: it is a symlink and a stale one flashes an
older image silently.

**2. Flash and baseline**

```bash
sudo dd if=result/iso/*.iso of=/dev/sda bs=4M status=progress conv=fsync
sync
sudo ./tests/usb-immutability.sh baseline /dev/sda
```

Baseline before the first boot. Firmware may write GPT or EFI variables at first
boot, and a later baseline cannot separate that from a write by the session.

**3. First boot**

Unplug the network cable. Gates print three verdicts, then
`STARTING — opening the wallet`.

- photograph the block
- `FAILED` prints its reason underneath: do not sign, power off, record the screen
- no wallet screen within 60 seconds: a watchdog prints the display manager journal

Optional: `faraday.verify=1` at the boot menu (`e`) adds a SHA-256 of the ISO region,
compare with `sudo sha256sum /dev/sda1`. Differs from the test-B baseline by design.

**4. Session — test seed only**

```bash
faraday-session-report
```

- every path listed is RAM-backed: `/`, `/nix/store`, `/nix/.rw-store`, `/tmp`,
  `/run`, or the session home
- import test seed, pair, sign one PSBT, export, confirm the signature

**5. Teardown**

Power off from the session.

- watch for `FARADAY: TEARDOWN-COMPLETE`; `TEARDOWN-INCOMPLETE` is a finding
- wait for power off, then unplug

**6. Verify immutability**

```bash
sudo ./tests/usb-immutability.sh verify /dev/sda
```

`PASS — the stick is byte-identical to its baseline`. Failure names the changed
16 MiB chunk: inside a partition means a filesystem write; first or last MiB outside
every partition means firmware wrote the GPT, so re-take the baseline.

**7. Second boot**

- no wallet and no wallet list
- `faraday-session-report` shows a fresh session, no files older than this boot
- test seed restores the wallet and signs again

**8. Afterwards**

Power off before unplugging, then boot the regular OS.

## Updating

Three scripts carry a version bump that would otherwise spread over an evening.

`scripts/faraday-maintain` is the entry point. It reports what is due across the
four clocks — the NixOS pin, the kernel series, the Sparrow input, the image — and
exits 10 when something has moved. With `--start` it begins the first input that is
behind, and stops there.

`scripts/faraday-update` moves one input and runs three gates in order: the lock,
configuration evaluation, and the kernel symbol audit, then the policy check. A
failure restores `flake.nix` and `flake.lock` and stops. It commits only when all
four pass, and it never builds.

Three things break on a NixOS bump, in that order: renamed options, which fail
evaluation; renamed kernel symbols, which fail the config build; and behaviour that
only shows at runtime. The first two are caught before a kernel is compiled. The
third is what the bench is for.

`scripts/audit-kernel-symbols` checks every symbol in the kernel block and in
`policy/network-kernel-symbols.txt` against the pinned kernel's Kconfig, reading the
source from the Nix store. A symbol that no longer exists is reported as dead when
it was `unset` — harmless, remove it — and as a failure when it was `no`, `yes` or
`module`, because the build will reject it.

## Publishing

`scripts/faraday-release` assembles a release from a passing run and refuses to
publish a mismatch: if the ISO on disk does not hash to the value in
`faraday-iso.sha256`, or the evidence file is missing or does not mention that hash,
nothing is produced.

It writes `dist/<date>-<sha12>/` holding the ISO, `SHA256SUMS`, `SHA256SUMS.minisig`,
`faraday-release.pub` (the key to verify the signature with),
the evidence file and `RELEASE-NOTES.md`, plus `dist/index.html`, `dist/LATEST` and a
copy of the public key at the root. Nothing is uploaded until the signature verifies
against `keys/release.pub`.
Without a signing key it stops rather than produce an unsigned release.

```bash
./scripts/faraday-release            # assemble
./scripts/faraday-release --upload   # assemble, then copy to the host
```

Publishing needs `gh` on PATH and authenticated; the release is created with
`gh release create` in `${FARADAY_REPO:-sovransystems/faraday-sparrow}`. The tag is
the version string, which is the same string the signature's trusted comment carries,
and it points at the commit recorded in `faraday-iso.sha256`. The upload is marked
pre-release unless `FARADAY_RELEASE_KIND=final` is set, because a build that has not
been through tests A and B should not present itself as finished on a download page.
An existing release is never overwritten: the script stops instead, and deleting one
is a deliberate act. `dist/index.html` and `dist/LATEST` are local conveniences and
are not uploaded.
Create the signing key once, keep the secret off the build machine, and commit the
public half:

```bash
minisign -G -p keys/release.pub -s ~/.config/faraday/release.key
```

A published hash shows a download arrived intact. It does not show provenance, which
needs a rebuild; do not describe the build as reproducible until two builds produce
identical bytes.

## Evidence rules

- write nothing to the stick, a disk or a network share; any write invalidates test B
- the console is write-only: photograph or transcribe
- capture order: pre-flight block, session report, teardown line, host verify output
- results in `tests/results/<date>-test{A,B}-<iso sha12>.md`, committed with the run
