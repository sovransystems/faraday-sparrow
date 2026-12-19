# Internal security review

**Review type:** internal static review, remediation, and targeted verification
**Independent audit:** none
**Configuration baseline:** `9c66dea053fe171c1b1e8424ae69d6ff2fa8bd86`
**Artifact-checker commit:** `d08084f5be8733c56cbc81aa1680326702bf2950`

This document describes the current state. The original pre-build review and its detailed historical analysis remain available in Git history.

## Executive assessment

The project now has a substantially stronger verification story than the original static review suggested:

- The NixOS configuration evaluates and builds.
- Kernel configuration errors are no longer ignored.
- The network policy is shared between host-side and runtime checks.
- The strict kernel configuration builds and passes its canonical policy check.
- Prohibited module-artifact mappings have been reviewed against Linux 6.12.93 Kconfig and Kbuild sources.
- Both module payloads in the inspected release-candidate ISO passed the mapped artifact check.

The principal remaining risks are not fixed by adding more module blacklists. They concern privileged local access, BadUSB, broad USB permissions, writable attached storage, development and production profile mixing, unnecessary closure contents, and the absence of verified boot.

The system should therefore be described as a security-focused release candidate with explicit limitations, not as an unconditionally exfiltration-proof signer.

## Current verification snapshot

### Release-candidate image

```text
SHA-256:
9ec2effd065de3dc8f3e6f3ed52c939eb52fa0853274630fd22c553a6acc9873
```

This is the canonical-policy release candidate. Older tested images must not be substituted for it in release evidence.

### Build-time and artifact results

| Check | Result | Scope |
|---|---|---|
| Strict kernel configuration | Pass | `ignoreConfigErrors = false`; configuration builds strictly |
| Canonical policy | Pass | All current policy entries satisfied |
| Policy classification | Complete for current snapshot | 46 symbols classified |
| Audited artifact relations | Checked | 47 direct or shared module relations |
| Evaluated full module output | Pass | 6,283 artifacts inspected |
| Release-candidate squashfs | Pass | 79 shipped module artifacts inspected |
| Release-candidate initrd | Pass | 79 shipped module artifacts inspected |
| EFI payload | Inspected | GRUB, rEFInd, and configuration; no Linux module payload |
| Negative control | Pass | Synthetic `ppp_generic.ko.xz` produced a match and exit status `1` |

No mapped prohibited module artifact was found in the inspected squashfs or initrd payload.

The checker distinguishes direct module producers from shared supporting artifacts. A shared-artifact match would require investigation and would not independently prove that a particular policy symbol was enabled.

The ISO inspection was performed manually. A fully repeatable build, ISO-inspection, and QEMU release workflow remains an engineering task.

### Runtime evidence

Earlier development images produced the following results:

- QEMU with an emulated e1000 NIC started Sparrow automatically.
- `ip link` showed only `lo`.
- `verify-airgap` reported `FARADAY: SEALED` and returned `0`.
- Real-USB boot succeeded.
- Camera operation succeeded on the tested hardware.
- The air-gap check passed on the tested hardware.
- The project amnesia/session-erasure test passed within its tested scope.

Expected QEMU warnings included unavailable camera and hardware-wallet devices. An `sshd` warning referred to the presence of the executable, not an active SSH service.

**The exact `9ec2effd…` release candidate has artifact-verification evidence but has not received a newly documented QEMU or hardware run in this verification session.** Its runtime release gate remains open.

## Original findings: current status

| ID | Current status | Summary |
|---|---|---|
| F1 | Fixed | Evaluation conflicts and invalid options were remediated; evaluation and builds completed |
| F2 | Fixed | Inherited all-hardware and firmware behavior was corrected |
| F3 | Fixed for the defined policy | Network coverage was expanded and consolidated into the canonical policy |
| F4 | Fixed | `ignoreConfigErrors` is disabled; strict configuration and runtime checks are used |
| F5 | Fixed | Build inputs are pinned and locked |
| F6 | Fixed with residual profile risk | Root is locked and `sudo` requires a password; development credentials and terminal access remain |
| F7 | Fixed | Documentation options are explicitly overridden |
| F8 | Open, accepted residual | No verified boot; physical image replacement remains possible |
| F9 | Partially mitigated | Wallet rules were added; BadUSB and broad USB/raw-device access remain |
| F10 | Accepted residual | X11 local-client isolation risk remains |
| F11 | Fixed | Kernel-hardening sysctls were added |
| F12 | Partially addressed | General installer packages and inactive `sshd` remain in the closure |
| F13 | Ongoing | Kernel and input updates require review, mapping maintenance, and retesting |
| F14 | Fixed | Sparrow startup and i3 integration use the actual wrapped executable and valid module configuration |

## Open findings and engineering decisions

### A1 — Privileged local access can undermine the static air gap

**Priority:** high
**Status:** documented; production hardening incomplete

The combination of terminal access, documented local credentials, `sudo`, USB storage, and loadable modules can allow privileged local code or a successful BadUSB chain to modify the running environment or introduce replacement modules.

Consequences:

- Compiled-out drivers do not prevent all later module introduction.
- Runtime verification is not a continuous integrity boundary.
- Absolute claims about exfiltration are invalid.

Planned work:

- Separate production and development profiles.
- Reduce unnecessary local privileges and access paths.
- Reassess module-loading policy as part of a coherent production design.
- Test the resulting profile rather than assuming a configuration change is sufficient.

### A2 — Attached storage and raw USB access are broader than the session model implies

**Priority:** high
**Status:** open

Volatile home state does not prevent writes to attached storage. Broad USB `uaccess` and `hidraw` rules also exceed a strict known-device allowlist.

Planned work:

- Document storage behavior precisely.
- Collect actual wallet vendor and product identifiers.
- Test narrower permissions against supported devices.
- Avoid claiming read-only storage behavior until it is enforced and tested.

### A3 — Development and production concerns share one profile

**Priority:** medium
**Status:** open

The current image is useful for development and testing but exposes behavior that should not automatically be carried into a production signer.

Profile separation must preserve a reproducible test path for the production image. A development-only successful test must not be presented as production verification.

### A4 — No verified boot

**Priority:** high impact, accepted residual
**Status:** not implemented

A physically modified image could behave maliciously while appearing normal. ISO hashing alone cannot detect this after provisioning.

Secure Boot, measured boot, and dm-verity require an explicit design, key-management story, update process, and adversarial testing. No small configuration patch should be presented as a solution.

### A5 — Closure surface remains larger than the signing application

**Priority:** medium
**Status:** open

The image contains general installer-related packages and an inactive `sshd` executable. Presence is not equivalent to an active network service, but unnecessary contents increase review scope and potential local attack surface.

Planned work:

- Inventory the closure.
- Distinguish runtime requirements from installer conveniences.
- Remove unnecessary components incrementally.
- Repeat boot, camera, QR, wallet, and verification tests after each material change.

### A6 — X11 local-client risk

**Priority:** accepted residual
**Status:** documented

The full Sparrow graphical stack currently relies on X11. A malicious local client can have greater visibility or input capability than a stronger isolation model would permit.

This risk is related to, but distinct from, remote network exposure.

### A7 — Verification mappings require maintenance

**Priority:** medium process requirement
**Status:** controlled for Linux 6.12.93; ongoing after updates

Kconfig symbols and module filenames do not map one-to-one. Composite modules, parent options, built-in objects, and legacy symbols require explicit treatment.

After a kernel update:

- Re-review Kconfig and Kbuild evidence.
- Update mappings only with source-backed reasons.
- Keep unknown or new policy symbols fail-closed.
- Run both positive and negative controls.
- Inspect actual release payloads rather than relying only on evaluated outputs.

### A8 — Release engineering is not yet fully repeatable

**Priority:** medium
**Status:** in progress

Repeatable ISO build and QEMU smoke-test scripts are still needed. Release evidence should bind runtime output to the exact ISO hash and source revision.

QEMU success does not replace hardware testing, and hardware success on an older image does not certify a new candidate.

## Accepted threat-model exclusions

The following remain outside the implemented controls:

- Compromised build inputs or build hosts
- Hardware and firmware implants
- Physical custody failures
- Observation of seed entry, screens, or QR codes
- Malicious USB devices that achieve a privileged local chain
- Malicious local X11 clients
- Forensic guarantees about memory or attached-storage erasure

These exclusions must remain visible in user-facing documentation.

## Positive engineering properties

- A single canonical network policy reduces configuration and runtime checker drift.
- Strict kernel configuration fails closed on prohibited settings.
- FireWire and USB gadget paths are included rather than assumed away.
- Artifact verification has an explicit, auditable mapping and a tested failure path.
- The runtime verifier was observed failing correctly on a networked host.
- Sparrow starts through the actual wrapped executable after i3 initialization.
- Runtime warnings distinguish device absence and executable presence from proof of service activity.
- Documentation now distinguishes volatile sessions from storage write prevention.

## Recommended order of work

1. Add repeatable build and QEMU smoke-test workflows.
2. Boot-test the exact `9ec2effd…` candidate and record hash-bound results.
3. Separate production and development profiles with explicit test coverage.
4. Narrow USB permissions only after collecting identifiers and testing devices.
5. Reduce unnecessary closure contents.
6. Repeat hardware, QR, and session-erasure testing.
7. Treat verified boot as a separate, carefully designed program.
