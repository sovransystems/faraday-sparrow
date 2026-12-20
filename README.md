# Faraday Sparrow

**A stateless Bitcoin signer using your laptop, a USB stick, and Sparrow.**

Turn a laptop you already own into an offline signing environment. Boot the USB, import your wallet from your own SeedQR, and use Sparrow to review and sign transactions over QR.

When you shut down, no wallet or signing session needs to remain on the signer. Next time, start a fresh session and bring your SeedQR again.

**No dedicated signing hardware. No custom wallet application. No signer wallet database to preserve.**

Your SeedQR brings the wallet back. The signer starts fresh.

> **Status:** release candidate. Kernel and artifact checks are passing, and development images have passed QEMU and real-USB tests. This is an internally reviewed project, not an independently audited product.

## How it works

### 1. Make your signer USB

Build Faraday Sparrow and flash it to a USB stick. The USB contains the signing environment—not your long-term wallet state.

### 2. Start a signing session

Boot your laptop from the USB. Sparrow starts in a fresh live environment with no network connection required.

Open a terminal with `Super+t` and verify the image before importing signing material:

```bash
ip link
verify-airgap
echo $?
```

The release gate requires only `lo`, `FARADAY: SEALED`, and exit status `0`.

### 3. Bring your wallet

Import your own SeedQR or another trusted seed backup into Sparrow for this session.

SeedQR import is signer-only. A SeedQR contains secret seed material: never import one supplied by a coordinator or another untrusted party, and protect it as carefully as a written seed backup.

For multisig or other complex wallets, restore the required wallet policy or descriptor information alongside the seed. A SeedQR alone does not describe every possible wallet.

### 4. Pair your coordinator once

Export the wallet's public output descriptor:

```text
File > Export Wallet > Output Descriptor
```

Import it into your watch-only coordinator. The coordinator can retain this public wallet information, so you do not need to pair again after every session.

It can monitor the wallet and prepare transactions, but it cannot spend without your signer.

### 5. Review and sign

The coordinator displays an unsigned PSBT as QR codes. Scan it with the signer, review the transaction in Sparrow, and sign it.

Check recipients, amounts, fees, and change behavior on the signer display. Return the signed PSBT to the coordinator by QR for broadcast.

### 6. Power off

End the session and power off the laptop.

Your seed backup remains with you. Your coordinator retains its public watch-only wallet. The signer requires no secret keys, wallet database, or previous session state for its next use.

Boot, restore, and sign again whenever you need it.

## Transaction flow

```text
Initial pairing:
Signer       -- public descriptor QR --> Watch-only coordinator

Each signing session:
Your SeedQR  -- seed import          --> Signer
Coordinator  -- unsigned PSBT QR     --> Signer
Signer       -- signed PSBT QR       --> Coordinator
Coordinator  -- broadcast            --> Bitcoin network
```

SeedQR import and coordinator communication are separate workflows.

## What stateless means

Stateless means the signer does not need to retain wallet secrets, wallet files, or signing-session state between uses. Each session is independent of previous signer sessions.

It does not mean attached storage cannot be written or that power loss guarantees forensic erasure.

## Why Faraday Sparrow

- **Ordinary hardware:** use an x86_64 laptop with a supported camera and a USB stick.
- **Upstream Sparrow:** use Sparrow's wallet interface, transaction review, and signing operations rather than a bespoke wallet application.
- **Fresh sessions:** restore the wallet when needed instead of preserving signer state.
- **Coordinator independence:** use a coordinator with a compatible PSBT-over-QR workflow.
- **Kernel-level network reduction:** listed network drivers and subsystems are disabled in the kernel configuration, not merely blacklisted.
- **Fail-closed configuration:** `ignoreConfigErrors` is disabled.
- **Shared verification policy:** build-time checks and `verify-airgap` use the same canonical policy.
- **Artifact inspection:** an audited mapping checks for prohibited kernel module artifacts.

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

Re-review `policy/network-kernel-artifacts.txt` against Kconfig and Kbuild after kernel updates.

## Flash

Identify the destination carefully with `lsblk`. Replace `/dev/sdX` with the **whole USB device**, not a partition:

```bash
sudo dd if=result/iso/*.iso of=/dev/sdX \
  bs=4M status=progress conv=fsync
sync
```

This erases the destination device.

## Verification status

The current release candidate is the image recorded in `faraday-iso.sha256`. That
file is written by `tests/run-release-checks.sh` on a fully passing run and is the
only authoritative copy of the hash; the matching
`tests/results/<date>-faraday-prod-<sha>.md` is its evidence. The hash is not
repeated here, because it changes with the image and a second copy in prose would
go stale.

Checked on that image: the generated kernel configuration matches the written
network policy with `ignoreConfigErrors = false`; 6,286 kernel module artifacts
were inspected against that policy, 47 relations, with nothing prohibited found;
the requested hardening symbols and sysctls are present; and 43 profile invariants
hold, including the ordering that puts the boot gates before the graphical session.

Observed on a running system in QEMU: the boot screen reported `SEALED`,
`READ-ONLY` and `CLEAN`, and the wallet opened afterwards.

Not yet done: any run on the target hardware, tests A (stateless reboot) and B (USB
immutability), and payload inspection of this image — the squashfs and initrd
inspection on record (`9ec2effd…`, 79 artifacts) was done on an older one. Until
those exist this is a host-checked candidate, not a verified release.

Two limits are worth stating plainly. A green boot screen says the machine is
sealed, not that the wallet opens: an earlier build passed all three gates and
could not start a session at all. And no gate proves the stick holds the bytes you
built — `READ-ONLY` is a mount flag, and a tampered image mounts read-only just as
happily. Only a digest you compare yourself speaks to the content.

The threat, the claim, the evidence and its limits are all in
[SECURITY.md](SECURITY.md).

## Production profile

`configuration.nix` is the development image: it keeps a terminal, password-
protected `sudo`, hardware-wallet support and a `nixos` login. The production
image layers `profiles/production.nix` on top of the same kernel policy:

```bash
nix build -L .#nixosConfigurations.faraday-prod.config.system.build.isoImage
```

It removes the terminal, `sudo`, the Nix CLI and the installer tooling, runs a
single session user with a RAM-backed home and locked console login, narrows
device permissions to the camera, keeps internal SATA/NVMe disks out of the
kernel's block layer, and installs a teardown that runs at shutdown.

Two extra acceptance checks come with it:

```bash
faraday-verify-media      # expect FARADAY: MEDIA-OK
faraday-session-report    # what this session wrote, and where
```

`verify-airgap` remains the release gate for both profiles. See [PRODUCTION.md](PRODUCTION.md) for what is implemented and what is still
unverified.

## Security boundary

Use controlled hardware and USB peripherals, protect physical custody of the signing media, and review every transaction on the signer.

The current image does not implement verified boot and retains development-oriented local access (`nixos` / `nixos`, terminal, and password-protected `sudo`). A RAM-backed session is not a storage write blocker.

The threat model covers BadUSB, privileged local modification, build-input trust, and hardware assumptions.

## Documentation

- [SECURITY.md](SECURITY.md) — the threat, the claim, the evidence, its limits, and
  the design decisions behind them
- [PRODUCTION.md](PRODUCTION.md) — what the production profile changes and why
- [TESTING.md](TESTING.md) — host checks, QEMU, and the bench checklist

Four documents, because there are four questions: what is this, what does it claim,
what does the production image do, and how do you check it.
