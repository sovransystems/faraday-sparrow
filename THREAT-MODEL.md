# Threat model

Faraday Sparrow is an experimental NixOS live-USB environment for running Sparrow as a Bitcoin transaction signer. Its intended communication channel is QR-based exchange of descriptors and PSBTs with a watch-only coordinator.

This document describes security controls and their limits. It is not an independent audit or a guarantee against every attacker.

## Assets and objectives

- Keep seed material and private keys out of the normal coordinator protocol.
- Disable defined kernel network paths rather than relying only on firewalls or module blacklists.
- Detect network-policy regressions before and after boot.
- Reduce routine session persistence through a RAM-backed live environment.
- Provide a separate signer display for transaction review.

Wallet descriptors and transaction history contain privacy-sensitive public information.

## Trust boundaries

### Online coordinator

The coordinator is untrusted. It supplies QR payloads and unsigned PSBTs and receives descriptors and signed transactions. The normal protocol does not intentionally reveal private keys.

A malicious coordinator can display false information, construct unintended transactions, or provide adversarial parser input. Review addresses, amounts, fees, and change behavior on the signer. This review is trustworthy only while the signer itself remains uncompromised.

### Live image and kernel

The image is trusted to run Sparrow faithfully and enforce the configured policy. The canonical policy, strict kernel configuration, runtime verifier, and artifact checker test defined properties; they are not a complete proof that no exfiltration mechanism exists.

### USB devices

Cameras and hardware-wallet support require USB access. A device is not trustworthy merely because it presents itself as a camera, keyboard, storage device, or wallet.

### Build environment

The build trusts the pinned Nixpkgs and Sparrow-related inputs, the Nix toolchain, and the build host. Pinning limits input drift; it does not make compromised inputs safe or establish bit-for-bit reproducibility.

## Controls and limits

### Kernel network policy

The policy disables listed wireless, Ethernet, USB-networking, virtual-network, USB-gadget, FireWire-networking, PPP/SLIP, and related legacy paths. `ignoreConfigErrors` is disabled so prohibited settings cannot be silently discarded.

This is a defined, testable policy. It does not prevent privileged modification or later introduction of replacement modules.

### Runtime verification

`verify-airgap` checks the running configuration, interfaces, modules, and selected service and device conditions. `FARADAY: SEALED` with exit status `0` describes that boot at that time; it is not continuous integrity monitoring.

### Module-artifact verification

The artifact checker classifies every current policy symbol and checks 47 audited module relations. Parent-only and legacy symbols depend on the configuration check, and built-in objects are not established by module-filename inspection.

Mappings must be reviewed after kernel updates. Checking an evaluated module output does not certify an ISO, and checking an ISO does not prevent subsequent replacement or out-of-tree modules.

### RAM-backed session

The live environment uses volatile session state, no swap, and volatile logging. This reduces routine persistence but does not:

- Prevent mounting or writing attached disks and USB storage.
- Stop privileged malware from copying secrets to persistent media.
- Undo explicit writes when power is removed.
- Guarantee secure erasure or forensic unrecoverability of memory.

An earlier development image passed the project session-erasure test within its tested scope; that is not a universal erasure guarantee.

## Attacks and residual risks

- **BadUSB and privileged local compromise:** the current image has terminal access, documented `nixos`/`nixos` credentials, password-protected `sudo`, USB storage support, and loadable modules. A successful privileged chain could alter the session or introduce modules, potentially restoring network functionality.
- **Evil-maid attacks and image replacement:** verified boot is not implemented. An ISO hash identifies an image file but does not authenticate a USB device after flashing or detect later modification.
- **Persistent-storage exposure:** volatile session state is not a storage write blocker.
- **Excessive USB permissions:** broad USB `uaccess` and `hidraw` access exceeds a strict known-device allowlist. Narrowing requires real device identifiers and compatibility testing.
- **Local graphical clients:** X11 local-client visibility and input risks remain.
- **Compromised build inputs or hosts:** a malicious build could leak secrets through QR codes, the display, storage, or another channel while appearing to behave correctly.
- **Hardware and firmware attacks:** malicious laptop firmware, implants, compromised cameras or wallets, side channels, and physical observation are outside the implemented controls.
- **Full-application attack surface:** full Sparrow is larger than a minimal signer, and QR transport still requires parsing untrusted data.

Production and development profiles have not yet been separated. Verified boot requires a dedicated design and validation effort, not a small configuration patch.

## Release checklist

1. Review source, lock-file changes, policy, and artifact mappings.
2. Run `scripts/check-kernel-config` and `scripts/check-kernel-artifacts`.
3. Build the ISO, record its SHA-256 hash, and inspect its actual squashfs and initrd module payloads.
4. Boot the exact ISO in QEMU with an emulated NIC; record `verify-airgap` output and exit status.
5. Test intended hardware, camera, QR workflows, and session-erasure behavior.
6. Record untested devices, warnings, and limitations without turning test evidence into absolute security claims.

Use only controlled USB devices. Protect SeedQR cards and other seed backups as carefully as written seed backups, and read `SECURITY_AUDIT.md` for current verification evidence and open findings.
