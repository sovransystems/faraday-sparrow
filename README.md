# Faraday Sparrow

Faraday Sparrow is an experimental NixOS live-USB environment for Bitcoin transaction signing with Sparrow. It combines a RAM-backed live session, a kernel built under an explicit network-disabled policy, and QR-based PSBT transport.

> **Security status:** release candidate. This project has received internal review and targeted testing, not an independent security audit. Read [THREAT-MODEL.md](THREAT-MODEL.md) and [SECURITY_AUDIT.md](SECURITY_AUDIT.md) before trusting it with meaningful funds.

## Overview

The intended workflow separates the offline signer from the online coordinator:

```text
Signer       -- output descriptor QR --> Watch-only coordinator
Coordinator  -- unsigned PSBT QR     --> Signer
Signer       -- signed PSBT QR       --> Coordinator
Coordinator  -- broadcast            --> Bitcoin network
```

The signer runs the full Sparrow application. The coordinator can be Sparrow desktop or another wallet that supports a compatible PSBT-over-QR workflow, including UR, BBQr, or base64 QR transport.

Descriptors, transaction data, and signatures cross this boundary. Private key material is intended to remain on the signer.

## Security design

- **Network-disabled kernel policy.** Wi-Fi, Bluetooth, Ethernet, USB networking, virtual network devices, FireWire networking, USB gadget networking, PPP/SLIP, and other listed paths are disabled in the kernel configuration.
- **Strict kernel configuration.** `ignoreConfigErrors` is disabled. A prohibited option that cannot be applied must fail the build rather than disappear silently.
- **Shared canonical policy.** The host-side configuration checker and guest `verify-airgap` command use the same tracked policy.
- **Module-artifact inspection.** An audited symbol-to-module mapping checks the evaluated module output. The release candidate’s squashfs and initrd payloads were also inspected directly.
- **RAM-backed live session.** The design uses no swap and volatile session state. This is not a storage write blocker or a guarantee of forensic erasure.
- **Reduced service surface.** Networking services are disabled. The inactive `sshd` executable and general installer packages still contribute to the image closure.

These controls reduce specific attack paths. They do not establish an unconditional guarantee that data cannot leave the machine.

## Requirements

- An x86_64 Linux build host with Nix and flakes enabled
- Sufficient disk space, memory, and time for a kernel build on an empty cache
- A USB flash device
- A supported camera for QR signing
- A compatible watch-only coordinator

Camera and hardware-wallet compatibility is hardware-dependent. Some newer laptop cameras require firmware that is not included in the image.

## Build

From a clean repository checkout:

```bash
nix build -L --show-trace \
  .#nixosConfigurations.faraday.config.system.build.isoImage

sha256sum result/iso/*.iso
```

Inputs are pinned through the flake lock file. Review lock-file updates rather than treating them as routine, invisible maintenance.

A declarative Nix build is not, by itself, a claim of bit-for-bit reproducibility across machines or a guarantee that build inputs are trustworthy.

## Verify the source configuration

Check the canonical kernel policy:

```bash
./scripts/check-kernel-config
```

Expected result:

```text
PASS: generated kernel configuration satisfies the network policy
```

Check the evaluated kernel module output:

```bash
./scripts/check-kernel-artifacts
```

The artifact checker covers every current policy symbol through an audited mapping. Parent-only and legacy symbols rely on the configuration check. The default artifact check does not extract or certify an ISO.

After a kernel update, review `policy/network-kernel-artifacts.txt` against the new Kconfig and Kbuild sources before relying on it.

## Flash

Identify the destination device carefully:

```bash
lsblk
```

Replace `/dev/sdX` with the **whole USB device**, not a partition. The following command destroys existing data on that device:

```bash
sudo dd if=result/iso/*.iso of=/dev/sdX \
  bs=4M status=progress conv=fsync
sync
```

An ISO hash identifies a particular image. It does not authenticate a USB device after flashing or prevent later physical tampering.

## First-boot release gate

Boot the exact image to be used, open a terminal in the guest, and run:

```bash
ip link
verify-airgap
echo $?
```

A passing result requires:

- Only `lo` in the interface listing
- `FARADAY: SEALED`
- Exit status `0`

Investigate every failure and unexplained warning.

QEMU runs without a camera or hardware wallet can produce expected warnings for those devices. A warning about the `sshd` executable means the binary is present; it does not mean the SSH service is running.

A result from an earlier image does not certify a newly built image.

## Signing workflow

### 1. Initialize the signer

Boot the USB and wait for Sparrow to start. Create or import the signing secret only in the environment you have decided to trust.

Sparrow supports Standard and Compact SeedQR workflows. A SeedQR contains the signing secret and must receive the same physical protection as a written seed backup.

### 2. Pair the watch-only coordinator

On the signer, export the wallet output descriptor as a QR code:

```text
File > Export Wallet > Output Descriptor
```

Import that descriptor into the coordinator. The descriptor reveals public wallet information and transaction privacy metadata, but it does not authorize spending by itself.

### 3. Review and sign

1. Construct the transaction in the coordinator and display its PSBT as QR codes.
2. On the signer, open the transaction from QR.
3. Verify recipient addresses, amounts, fees, and change behavior on the signer display.
4. Sign only if the complete transaction matches your intent.
5. Return the signed PSBT to the coordinator by QR and broadcast it from the coordinator.

A coordinator can display false information on its own screen. Treat the signer display as authoritative only while the signer itself remains trustworthy.

### 4. End the session

Close Sparrow, power off the machine, and disconnect the signing media.

Power loss ends the RAM-backed live session, but it does not erase attached storage, undo explicit writes, or establish a forensic guarantee that all remnants are unrecoverable.

## Local access and kiosk limitations

Useful i3 bindings include:

| Binding | Action |
|---|---|
| `Super+t` | Open a terminal |
| `Super+f` | Toggle fullscreen |
| `Super+q` | Close the focused window |
| `Super+Shift+e` | Exit i3 |

The current image retains development-oriented local access:

- User: `nixos`
- Password: `nixos`
- Root account: locked
- `sudo`: password-protected

Terminal access, `sudo`, USB storage, and loadable kernel modules mean a privileged local process or a successful BadUSB chain could potentially reconfigure the system or introduce replacement modules.

Production and development profiles have not yet been separated.

## Hardware and USB considerations

- Use only cameras and other USB devices you control.
- Hardware-wallet support is present, but USB and `hidraw` permissions are broader than necessary for a final least-privilege profile.
- Narrowing those rules requires actual vendor and product IDs followed by device testing.
- USB storage is not write-blocked. Volatile home directories do not prevent writes to internal disks or attached media.

## Current verification status

The release-candidate ISO and its artifact-verification results are recorded in [SECURITY_AUDIT.md](SECURITY_AUDIT.md).

Earlier development images passed QEMU and real-USB tests. The exact canonical-policy release candidate still requires a documented QEMU run on that same ISO before release, followed by hardware testing appropriate to the intended deployment.

## Project documentation

- [THREAT-MODEL.md](THREAT-MODEL.md): assets, trust boundaries, controls, and exclusions
- [SECURITY_AUDIT.md](SECURITY_AUDIT.md): internal review, remediation status, and verification evidence
- [WHY-NOT.md](WHY-NOT.md): alternatives and design trade-offs

## Near-term engineering priorities

1. Add repeatable ISO build and QEMU smoke-test workflows.
2. Boot-test and record results for the exact release-candidate image.
3. Separate development and production profiles.
4. Narrow USB permissions only after device identification and testing.
5. Reduce unnecessary closure contents.

Verified boot remains unimplemented. It requires a dedicated design and validation effort, not a small configuration patch.
