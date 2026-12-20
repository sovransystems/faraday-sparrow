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

Runtime gates (`verify-airgap`, `faraday-verify-media`,
`faraday-verify-volatile`, tests A and B) are still open for this image. This
section records a host-checked candidate, not a verified release.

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

No mapped prohibited module artifact was found in the squashfs or initrd payload
of ISO `9ec2effd…` (`tests/results/archive/faraday-iso-artifact-verification.txt`).
That inspection has not been repeated for the image named in `faraday-iso.sha256`,
because the harness inspects the kernel module tree, not the image payloads.

Parent-only and legacy policy symbols rely on the configuration check. Artifact mappings must be reviewed when the kernel changes. Checking a module tree does not prevent later privileged introduction of replacement modules.

## Stateless-session evidence and limits

Earlier development images passed the project session-erasure test within its tested scope. The live design uses RAM-backed state, no swap, and volatile logging.

This supports the intended workflow: no secret keys, wallet database, or previous signing session need to remain on the signer for its next use.

It does not prove that attached storage cannot be written, that privileged malware cannot copy secrets, or that power loss guarantees forensic erasure.

A SeedQR restores seed material. Multisig and other complex wallets can also require descriptor or policy restoration.

## Runtime evidence

Earlier development images achieved the following results:

- Sparrow started automatically in QEMU.
- An emulated e1000 NIC did not produce a guest network interface.
- `ip link` showed only `lo`.
- `verify-airgap` reported `FARADAY: SEALED` and returned `0`.
- Real-USB boot and camera operation succeeded on the tested hardware.
- The hardware air-gap check and project session-erasure test passed.

The exact candidate above has completed artifact inspection. Repeating QEMU and hardware tests against this exact hash is the remaining runtime release gate.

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
6. Production-profile configuration and remaining untested areas.
7. Documentation that matches the tested image.
