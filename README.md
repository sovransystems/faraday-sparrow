# Faraday Sparrow

Sparrow Bitcoin signing on an ordinary x86_64 laptop, booted from a USB stick. No
network stack. No persistent storage. The seed lives in RAM for the session and the
stick is unchanged by it.

## Get it

Releases are published at `https://github.com/sovransystems/faraday-sparrow/releases`.
Each release carries the ISO, `SHA256SUMS`, a signature over it, the public key, the
evidence file from the run that checked it, and release notes. Download them all into
one directory; the check needs them side by side.

The release is marked pre-release until the image has been through tests A and B on
real hardware. Read the `## Status` section of the release notes before trusting it
further than the checks listed there.

Verify before writing. Linux and macOS:

```bash
sha256sum -c SHA256SUMS          # macOS: shasum -a 256 -c SHA256SUMS
minisign -Vm SHA256SUMS -p faraday-release.pub
```

Windows:

```powershell
Get-FileHash .\nixos-minimal-faraday-prod-x86_64-linux.iso -Algorithm SHA256
```

The hash shows the download arrived intact. It does not show the image came from
this source; that needs a rebuild, and the build is not yet proven reproducible.

## Flash

Write the image raw. Do not use Ventoy, YUMI or any multiboot tool: they put a
loader in front of the ISO, and the boot gates were tested against a stick written
as an image. `dd` erases the whole target device; take the device, never a
partition.

**Linux**

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN     # target must show TRAN=usb
sudo dd if=nixos-minimal-faraday-prod-x86_64-linux.iso of=/dev/sda bs=4M status=progress conv=fsync
sync
```

**macOS** — the raw device, with the `r` prefix, is several times faster:

```bash
diskutil list                            # identify diskN, not diskNs1
diskutil unmountDisk /dev/diskN
sudo dd if=nixos-minimal-faraday-prod-x86_64-linux.iso of=/dev/rdiskN bs=4m
```

**Windows** — there is no `dd`. Use Rufus and choose DD mode when it asks how to
write a Linux image, or use balenaEtcher. ISO mode is untested here.

**Secure Boot must be off.** The image is not signed by Microsoft, so firmware with
Secure Boot enabled refuses to boot it. Disable it in firmware setup first; the image
contains no shim.

## Use

1. Boot the stick.
2. Three verdicts appear before anything else: `SEALED`, `READ-ONLY`, `CLEAN`. A
   failed gate keeps Sparrow closed and prints its reason.
3. Import your SeedQR, pair the coordinator, review and sign the PSBT.
4. Enter your passphrase and sign.
5. Power off, then unplug.

## Build

```bash
nix build -L .#nixosConfigurations.faraday-prod.config.system.build.isoImage
sha256sum result/iso/*.iso
```

`configuration.nix` alone is the development image. `profiles/production.nix` is the
release image.
## Status

Host checks pass on this image: kernel configuration against policy with
`ignoreConfigErrors = false`, 6,535 kernel module artifacts inspected (47 relations,
none prohibited), hardening symbols present, 43 profile invariants.

In QEMU, on the image named in `faraday-iso.sha256`, the three gates report
`SEALED`, `READ-ONLY`, `CLEAN` and Sparrow opens on the wallet view with no
first-run prompt.

Not done: hardware runs, test A, test B, camera, SeedQR import, QR signing, payload
inspection of this image. The image is a candidate, not a release. Hash, commit and
evidence path: `faraday-iso.sha256`.

## Documents

- `SECURITY.md` — claim, gates, evidence, scope
- `PRODUCTION.md` — what the release image changes
- `TESTING.md` — host checks, QEMU, bench procedure

## License

Copyright 2026 Faraday Sparrow. Licensed under the Apache License, Version 2.0 —
the full text is in `LICENSE`.

The ISO also contains software under other licenses: Sparrow (Apache-2.0), the Linux
kernel and bootloader (GPL-2.0), and NixOS packages under their own terms. Each keeps
its own license and copyright; nothing here changes them.
