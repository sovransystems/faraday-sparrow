# Threat model

## Security objective

Faraday Sparrow lets an online coordinator construct and broadcast Bitcoin transactions while a separate signer holds the keys and reviews the transaction.

The design concentrates on three risks: unintended network connectivity, exposure of keys to the coordinator, and routine persistence of signing-session state.

## Protected assets

- Seed material and private keys
- Integrity of transaction review and signing
- Wallet descriptors, addresses, and transaction privacy
- Integrity of the signing image

## Trust assumptions

| Component | Assumption |
|---|---|
| Online coordinator | Untrusted; it can provide malformed or deceptive inputs |
| Signer OS and application | Trusted to enforce policy and display transactions accurately |
| Laptop, camera, and firmware | Trusted hardware platform; implants are outside the threat model |
| USB peripherals | Must be controlled by the user |
| Build inputs and host | Pinned and reviewed, but still trusted |
| Physical custody | Required; verified boot is not currently implemented |

## Controls

### Network-disabled kernel policy

Listed wireless, Ethernet, USB-networking, virtual-network, USB-gadget, FireWire-networking, PPP/SLIP, and legacy paths are disabled in the kernel configuration.

`ignoreConfigErrors` is disabled. The canonical policy is checked in the generated configuration and again by `verify-airgap` in the booted environment.

### Artifact verification

All current policy symbols have an audited classification. The checker covers 47 direct or shared module-artifact relations and has a tested failure path.

The release candidate's squashfs and initrd payloads were inspected directly. Neither contained a mapped prohibited module artifact.

### QR transport

The normal protocol carries descriptors and PSBTs, not private keys. A malicious coordinator can still construct undesirable transactions or supply adversarial parser input, so transaction review remains essential.

### Volatile live session

RAM-backed state, no swap, and volatile logging reduce routine session persistence. They do not prevent writes to attached storage or establish forensic erasure.

## Attacker coverage

| Threat | Current response |
|---|---|
| Accidental network use | Network paths disabled in kernel policy; networking services disabled; runtime verification |
| Policy regression during a build | Strict configuration and canonical policy checker |
| Prohibited modules shipped in the image | Audited artifact mapping and direct payload inspection |
| Key theft by the coordinator | Keys are outside the coordinator protocol |
| Deceptive transaction construction | Review outputs, amounts, fees, and change on the signer |
| Routine persistence after shutdown | RAM-backed live session and volatile state |
| BadUSB leading to privileged local execution | Not a hard boundary in the current development-oriented profile |
| Physical replacement of the signing image | Not prevented; verified boot is unimplemented |
| Compromised build inputs, hardware, or firmware | Outside the implemented controls |

## Privileged local modification

The current image includes terminal access, documented local credentials, password-protected `sudo`, USB storage support, and loadable kernel modules.

A successful BadUSB chain or other privileged local process could modify the session or introduce replacement modules. Static kernel and artifact checks describe the delivered image; they do not create a continuing integrity boundary against such an attacker.

Separating development and production profiles is therefore a priority.

## Operational requirements

1. Build or obtain the image from a source you trust and record its hash.
2. Maintain physical custody of the signing media.
3. Use controlled USB peripherals and attach no unnecessary storage.
4. Run `verify-airgap` on the exact image before importing signing material.
5. Review transactions on the signer, not only on the coordinator.
6. Protect SeedQR cards and other backups as seed material.

## Planned hardening

- Repeatable build, ISO-inspection, and QEMU workflows
- Separate development and production profiles
- Least-privilege USB rules based on tested device identifiers
- Reduced installer and service closure
- Verified boot as a dedicated design and validation program
