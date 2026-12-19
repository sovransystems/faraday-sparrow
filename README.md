# Faraday Sparrow

**Full Sparrow, offline by design, on a NixOS live USB.**

Faraday Sparrow turns an x86_64 laptop into a QR-based Bitcoin transaction signer. It combines the complete Sparrow application, a network-disabled kernel policy, and a RAM-backed signing session.

A watch-only coordinator prepares and broadcasts transactions. Faraday Sparrow reviews and signs them over QR; seed material and private keys are not part of that exchange.

> **Status:** release candidate. Kernel and artifact checks are passing, and development images have passed QEMU and real-USB tests. This is an internally reviewed project, not an independently audited product.

## Design

- **Full Sparrow:** use Sparrow's transaction review and PSBT tooling on the signing display.
- **Kernel-level network reduction:** listed network drivers and subsystems are disabled in the kernel configuration, not merely blacklisted in userspace.
- **Fail-closed configuration:** `ignoreConfigErrors` is disabled, so prohibited settings cannot be silently discarded.
- **Shared verification policy:** build-time checks and the guest `verify-airgap` command use the same canonical policy.
- **Artifact inspection:** an audited symbol-to-module mapping checks for prohibited kernel module artifacts.
- **Volatile session:** the live environment uses RAM-backed session state, no swap, and volatile logging.
- **Pinned build inputs:** Nix and `flake.lock` define the image; each release is identified by its ISO SHA-256 hash.

## Transaction flow

```text
Signer       -- output descriptor QR --> Watch-only coordinator
Coordinator  -- unsigned PSBT QR     --> Signer
Signer       -- signed PSBT QR       --> Coordinator
Coordinator  -- broadcast            --> Bitcoin network
```

The coordinator can watch addresses and construct transactions, but it cannot spend without a signature from the signer.

## Build

Requirements: an x86_64 Linux host with Nix and flakes enabled, sufficient resources for a kernel build, and a USB flash device.

```bash
nix build -L --show-trace \
  .#nixosConfigurations.faraday.config.system.build.isoImage

sha256sum result/iso/*.iso
```

The first uncached build may compile the kernel. Review `flake.lock` changes as part of the release process.

## Verify the configuration

```bash
./scripts/check-kernel-config
./scripts/check-kernel-artifacts
```

The first command validates the generated kernel configuration. The second checks mapped artifacts in the evaluated module output.

The artifact mapping is specific to the reviewed kernel source. Re-review `policy/network-kernel-artifacts.txt` after kernel updates.

## Flash

Identify the destination carefully with `lsblk`. Replace `/dev/sdX` with the **whole USB device**, not a partition:

```bash
sudo dd if=result/iso/*.iso of=/dev/sdX \
  bs=4M status=progress conv=fsync
sync
```

This erases the destination device.

## Use

### 1. Boot and verify

Open a terminal with `Super+t` and run:

```bash
ip link
verify-airgap
echo $?
```

The release gate requires:

- Only `lo` in the interface listing
- `FARADAY: SEALED`
- Exit status `0`

Run this gate on the exact image before importing signing material. Investigate failures and unexplained warnings.

### 2. Pair the coordinator

Create or import the signing wallet in Sparrow, then export its output descriptor:

```text
File > Export Wallet > Output Descriptor
```

Import the descriptor into the watch-only coordinator. Standard and Compact SeedQR workflows are supported through Sparrow; protect SeedQR cards as seed backups.

### 3. Review and sign

1. Construct the transaction in the coordinator and display its PSBT as QR codes.
2. Open the transaction from QR on the signer.
3. Verify recipient addresses, amounts, fees, and change behavior on the signer display.
4. Sign and return the signed PSBT by QR.
5. Broadcast from the coordinator.

Sparrow desktop or another coordinator with a compatible UR, BBQr, or base64 QR workflow can be used. Test the complete workflow with your chosen coordinator before production use.

### 4. End the session

Close Sparrow and power off the machine. The RAM-backed session ends, although this does not undo explicit writes to attached storage.

## Verification status

Current release candidate:

```text
SHA-256: 9ec2effd065de3dc8f3e6f3ed52c939eb52fa0853274630fd22c553a6acc9873
```

| Verification | Result |
|---|---|
| Strict kernel configuration | Passed |
| Canonical network policy | Passed |
| Candidate squashfs artifact inspection | Passed; 79 modules inspected |
| Candidate initrd artifact inspection | Passed; 79 modules inspected |
| Checker failure-path testing | Passed |
| QEMU development-image test | Passed |
| Real-USB development-image test | Passed |
| Exact-candidate QEMU and hardware run | Next release step |

Earlier QEMU testing confirmed Sparrow autostart, only `lo`, and `FARADAY: SEALED` with status `0`. Real-USB testing covered boot, camera operation, the air-gap check, and the project session-erasure test.

See [SECURITY_AUDIT.md](SECURITY_AUDIT.md) for evidence and scope.

## Security boundary

Use controlled hardware and USB peripherals, protect physical custody of the signing media, and review every transaction on the signer.

The current image does not implement verified boot and retains development-oriented local access (`nixos` / `nixos`, terminal, and password-protected `sudo`). A RAM-backed session is not a storage write blocker.

These boundaries, including BadUSB and privileged local modification, are defined in [THREAT-MODEL.md](THREAT-MODEL.md).

## Documentation

- [THREAT-MODEL.md](THREAT-MODEL.md) — controls, assumptions, and attacker coverage
- [SECURITY_AUDIT.md](SECURITY_AUDIT.md) — verification evidence and engineering backlog
- [WHY-NOT.md](WHY-NOT.md) — alternatives and design trade-offs

Next engineering milestones are repeatable build and QEMU scripts, exact-candidate runtime testing, a separate production profile, narrower USB permissions, and closure reduction. Verified boot is a separate long-term program.
