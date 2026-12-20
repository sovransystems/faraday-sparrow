# Security review

**Review type:** internal engineering review and targeted verification
**Independent audit:** none
**Configuration baseline:** `9c66dea053fe171c1b1e8424ae69d6ff2fa8bd86`
**Artifact-checker commit:** `d08084f5be8733c56cbc81aa1680326702bf2950`

## Assessment

Faraday Sparrow implements stateless signing sessions with upstream Sparrow, a live NixOS image, and user-supplied seed and wallet-policy restoration.

The original build, option-merging, pinning, and fail-open kernel-configuration findings have been remediated. The project now has a strict kernel build, a shared canonical policy, runtime verification, and source-audited module-artifact checks.

The current release candidate passes its defined static and artifact checks. The next milestone is operational hardening: exact-image runtime validation, a production profile, narrower USB permissions, and a smaller closure.

The detailed pre-build review remains available in Git history.

## Release candidate

`faraday-iso.sha256` is the authoritative record of the image under test: hash,
ISO name, commit, date and the matching `tests/results/` evidence file. The value
is not copied here, because the image hash changes with every commit to this
repository and a prose duplicate would be stale most of the time.

The three boot gates (`verify-airgap`, `faraday-verify-media`,
`faraday-verify-volatile`) have been observed passing on a running system in
QEMU on this candidate build. Tests A and B are still open, and nothing has been
run on hardware. This section records a host-checked candidate, not a verified
release.

## Verification evidence

| Check | Result | Scope |
|---|---|---|
| Strict kernel configuration | Pass | `ignoreConfigErrors = false` |
| Canonical network policy | Pass | 46 policy symbols |
| Artifact classification | Complete | Every current policy symbol classified |
| Audited artifact relations | Checked | 47 direct or shared relations |
| Evaluated full module output | Pass | 6,286 artifacts inspected |
| Squashfs payload inspection | Pass on ISO `9ec2effd…` | 79 shipped artifacts; not re-run for the current image |
| Initrd payload inspection | Pass on ISO `9ec2effd…` | 79 shipped artifacts; not re-run for the current image |
| EFI payload | Inspected | No Linux kernel-module payload |
| Artifact negative control | Pass | Synthetic `ppp_generic.ko.xz` returned status `1` |
| Runtime negative control | Pass | Networked host returned `FARADAY: BREACHED` and status `1` |
| Profile static invariants | Pass | 43 checks in `tests/static-checks.sh` |

No mapped prohibited module artifact was found in the squashfs or initrd payload
of ISO `9ec2effd…` (`tests/results/archive/faraday-iso-artifact-verification.txt`).
That inspection has not been repeated for the image named in `faraday-iso.sha256`,
because the harness inspects the kernel module tree, not the image payloads.

Parent-only and legacy policy symbols rely on the configuration check. Artifact mappings must be reviewed when the kernel changes. Checking a module tree does not prevent later privileged introduction of replacement modules.

## What host-side checks cannot see

Every check above passed on an image whose graphical session could not start.
`environment.systemPackages = lib.mkForce [...]` had replaced NixOS's core package
set, so the session inherited a PATH without `mkdir`, `systemctl` or
`dbus-update-activation-environment`; lightdm's session died before i3 ran, and
lightdm was restarted until systemd timed it out. Two of the three boot gates were
also inert: their wrappers were built with `writeShellScriptBin "x" (storePath)`,
which produces a one-line script that execs a non-executable file. They exited 127
for their entire existence and reported `FAILED` without a reason.

None of this is visible to a configuration, artifact or static evaluation, because
none of it starts a process. The lesson belongs in the release process rather than
in a footnote: a passing pre-flight is evidence about the kernel and the media, and
nothing at all about whether the product runs. Releases therefore need a runtime
step that opens the wallet, and failures need to say why on the screen — which is
what the pre-flight report, the display-manager report and the kiosk watchdog now
do.

## Stateless-session evidence and limits

Earlier development images passed the project session-erasure test within its tested scope. The live design uses RAM-backed state, no swap, and volatile logging.

This supports the intended workflow: no secret keys, wallet database, or previous signing session need to remain on the signer for its next use.

It does not prove that attached storage cannot be written, that privileged malware cannot copy secrets, or that power loss guarantees forensic erasure.

A SeedQR restores seed material. Multisig and other complex wallets can also require descriptor or policy restoration.

## Runtime evidence

Observed on a running system, in QEMU, on rebuilds of this candidate profile.
The exact hash and its evidence file are in `faraday-iso.sha256`; the image
measured is the one that file names, not an earlier one from this work.

| Observation | Result |
|---|---|
| Pre-flight air gap | `SEALED` — no network drivers, radios or daemons in the running kernel |
| Pre-flight boot media | `READ-ONLY` — medium mounted read-only, no writable overlay |
| Pre-flight storage | `CLEAN` — no other disk, no swap, no hibernate target |
| Media gate detail | `FARADAY: MEDIA-OK` (10 pass, 2 warn) once the gate was executable |
| Wallet screen | Sparrow opened fullscreen through the kiosk session |
| Session teardown | **Not yet observed** |
| Test A — stateless reboot | **Not yet run on hardware** |
| Test B — USB immutability | **Not yet run** |
| Camera, SeedQR import, QR signing | **Not yet run on intended hardware** |

Earlier development images also showed that an emulated e1000 NIC produced no guest
interface and that `ip link` listed only `lo`. Those were different images and are
not evidence for this one.

Because the gates only became executable during this work, none of the earlier
"passing" runs constitute runtime evidence for anything.

## Remediation summary

| Original findings | Current state |
|---|---|
| F1, F7, F14 — evaluation, options, and i3 integration | Fixed; evaluation and builds completed |
| F2 — inherited hardware and firmware behavior | Fixed |
| F3 — incomplete network coverage | Fixed for the current canonical policy |
| F4 — ignored kernel configuration errors | Fixed; strict build enabled |
| F5 — unpinned build inputs | Fixed; inputs pinned and locked |
| F6 — root and sudo defaults | Root locked and sudo password required; development access remains |
| F9 — hardware-wallet support and USB risk | Wallet support added; broad USB access and BadUSB remain |
| F10 — X11 local-client risk | Accepted residual |
| F11 — kernel-hardening sysctls | Implemented |
| F12 — unnecessary closure contents | Partially addressed |
| F13 — maintenance of aging inputs | Ongoing release process |
| F8 — no verified boot | Open, accepted residual |
| F15 — boot gates that could not execute | Fixed; wrappers interpolate script text with `builtins.readFile`, and `static-checks` rejects the anti-pattern |
| F16 — production package set replaced the core set, so the kiosk could not start | Fixed; `corePackages` retained, session tools named explicitly, and the failure is now reported on screen |

## Engineering backlog

| Priority | Work item | Intended outcome |
|---|---|---|
| P1 | Repeatable build and QEMU scripts | Hash-bound, repeatable release evidence |
| P1 | Test the exact candidate in QEMU and on hardware | Close the runtime release gate |
| P1 | Separate development and production profiles | Reduce local access without losing testability |
| P1 | Define storage and USB least-privilege policy | Narrow permissions using tested device identifiers |
| P2 | Reduce installer and inactive-service closure | Smaller review and attack surface |
| P2 | Maintain artifact mappings across kernel updates | Preserve fail-closed verification |
| Long term | Design verified boot | Address physical image replacement |

These are hardening and release-engineering tasks, not failures of the currently passing kernel and artifact checks.

## Accepted residuals

- BadUSB or another path to privileged local modification
- Physical image replacement before verified boot exists
- X11 local-client visibility and input capabilities
- Compromised build inputs or build hosts
- Hardware and firmware implants
- Physical observation of seeds, screens, or QR codes
- Writes to attached storage and limits of forensic erasure

## Release acceptance criteria

A production release should record:

1. Source commit and lock-file review.
2. Passing canonical configuration and artifact checks.
3. ISO hash and direct inspection of shipped module payloads.
4. QEMU results tied to that exact ISO hash.
5. Camera, SeedQR import, QR signing, air-gap, and independent-session tests on intended hardware.
6. Proof that the wallet screen actually opens on the tested image: a passing
   pre-flight is not sufficient evidence that the product works.
7. Production-profile configuration and remaining untested areas.
8. Documentation that matches the tested image.
