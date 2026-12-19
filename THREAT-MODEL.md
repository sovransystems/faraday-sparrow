# Threat model

## The ordinary threat, and the answer

You sign on a computer that is online and whose OS you cannot fully trust. Sparrow
runs there with your keys loaded. Malware in that OS reads them — at import, while
signing, or from storage afterwards. Commodity malware that searches for wallet
files and seed phrases is enough; no targeted attacker is required.

The answer is not a second device. Do the signing on the same machine, booted from
a verified image, with that OS not running and no network. Malware can only take
what it can reach: while the signer runs, the compromised OS has no process, no
filesystem view and no network path; the seed lives in RAM belonging to the
signer; and nothing is written to persistent storage, so nothing waits for that OS
to come back.

Everything below is the detail behind that paragraph. The gates that keep it
honest are in `tests/`, and the storage half of the claim is in
`docs/AMNESIA-CLAIM.md`.

## Security objective

Faraday Sparrow provides stateless signing sessions using an ordinary laptop, a live USB, and Sparrow.

The USB supplies the signing environment. The user's seed backup supplies the secret for each session. A watch-only coordinator retains public wallet state and communicates with the signer through descriptors and PSBTs.

The design concentrates on four goals:

- Require no persistent secret or wallet state on the signer.
- Keep private keys out of the coordinator protocol.
- Disable defined network paths in the kernel configuration.
- Give the user a separate display for transaction review.

## Stateless signing model

Each signing session is independent of previous signer sessions. The signer does not need to retain seed material, a wallet database, or a previous signing session.

The coordinator normally retains the public descriptor and watch-only wallet, so pairing does not need to be repeated after every boot.

For multisig or other complex wallets, restoring the wallet can require descriptor or policy information in addition to seed material. A SeedQR is not a complete description of every wallet.

Statelessness describes the session lifecycle. It is not a storage-write prohibition or a forensic-erasure guarantee.

## Protected assets

- Seed material and private keys
- Integrity of transaction review and signing
- Wallet descriptors, addresses, and transaction privacy
- Integrity of the signing image

## Trust assumptions

| Component | Assumption |
|---|---|
| Online coordinator | Untrusted; it can provide malformed or deceptive inputs |
| SeedQR or other seed backup | Created and controlled by the user |
| Signer OS and Sparrow | Trusted to enforce policy and display transactions accurately |
| Laptop, camera, and firmware | Trusted hardware platform; implants are outside the threat model |
| USB peripherals | Controlled by the user |
| Build inputs and host | Pinned and reviewed, but still trusted |
| Physical custody | Required; verified boot is not implemented |

## Separate QR workflows

### Seed import

SeedQR import is signer-only and transfers secret seed material into the signer.

Import only SeedQR backups you created and control. Never import one supplied by a coordinator or another untrusted party: the supplier could know the seed and control the resulting wallet.

Keep seed-entry and SeedQR screens private. A person or camera that captures the SeedQR can capture the wallet secret.

### Coordinator protocol

The coordinator protocol normally carries output descriptors, unsigned PSBTs, and signed PSBTs. Private keys are not part of that protocol.

A malicious coordinator can still construct undesirable transactions or supply adversarial parser input. Review recipients, amounts, fees, and change behavior on the signer.

## Controls

### Network-disabled kernel policy

Listed wireless, Ethernet, USB-networking, virtual-network, USB-gadget, FireWire-networking, PPP/SLIP, and legacy paths are disabled in the kernel configuration.

`ignoreConfigErrors` is disabled. The canonical policy is checked in the generated configuration and again by `verify-airgap` in the booted environment.

### Artifact verification

All current policy symbols have an audited classification. The checker covers 47 direct or shared module-artifact relations and has a tested failure path.

The release candidate's squashfs and initrd payloads were inspected directly. Neither contained a mapped prohibited module artifact.

### Volatile live session

RAM-backed state, no swap, and volatile logging support sessions that do not require persistent signer state.

These mechanisms do not prevent writes to attached storage or establish secure erasure.

## Attacker coverage

| Threat | Current response |
|---|---|
| Accidental network use | Network paths disabled in kernel policy; networking services disabled; runtime verification |
| Policy regression during a build | Strict configuration and canonical policy checker |
| Prohibited modules shipped in the image | Audited artifact mapping and direct payload inspection |
| Key theft through the normal coordinator protocol | Private keys are outside that protocol |
| Deceptive transaction construction | Review the transaction on the signer |
| Dependence on persistent signer wallet state | Restore the wallet for each independent session |
| BadUSB leading to privileged local execution | Not a hard boundary in the current development-oriented profile |
| Physical replacement of the signing image | Not prevented; verified boot is unimplemented |
| Compromised build inputs, hardware, or firmware | Outside the implemented controls |

## Privileged local modification

Two profiles exist, and they are not the same security story.

`faraday` (development) keeps a terminal, documented local credentials and
password-protected `sudo`. It is a build and debugging target; it is not a
boundary and was never meant to be one.

`faraday-prod` removes the terminal from the image and from the window manager's
bindings, gives the kiosk user no general `sudo`, drops the installer and unneeded
tooling, blacklists the internal storage controllers, and remounts the boot medium
read-only before the session starts.

What remains in both: kernel modules are loadable by root, and no static check
creates a continuing integrity boundary against an attacker who already has
privileged local execution. The kernel and artifact checks describe the delivered
image; they do not police it afterwards. The production profile's runtime gates
have not yet been run — see `README.md` "Verification status".

## Operational requirements

1. Build or obtain the image from a source you trust and record its hash.
2. Maintain physical custody of the signing media.
3. Use controlled USB peripherals and attach no unnecessary storage.
4. Run `verify-airgap` on the exact image before importing signing material.
5. Import only your own trusted seed backup.
6. Restore any descriptor or policy information required by the wallet.
7. Review transactions on the signer, not only on the coordinator.
8. Protect SeedQR cards and other backups as secret wallet material.

## Planned hardening

- Verified boot as a dedicated design and validation program
- Runtime validation of `faraday-prod` on hardware (the three gates, tests A and B)
- Reducing the remaining trusted base: firmware, keyboard/EC, build host
