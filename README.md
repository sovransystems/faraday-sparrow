# Faraday Sparrow

Sparrow Bitcoin signing on an ordinary x86_64 laptop, booted from a USB stick. No
network stack. No persistent storage. The seed lives in RAM for the session and the
stick is unchanged by it.

## Use

1. Verify the ISO hash against `faraday-iso.sha256`, then flash the ISO to a USB
   stick. See `TESTING.md`.
2. Boot the stick. Three verdicts appear before anything else: `SEALED`,
   `READ-ONLY`, `CLEAN`. A failed gate keeps Sparrow closed and prints the reason.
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

## Flash

```bash
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN     # target must show TRAN=usb
sudo dd if=result/iso/*.iso of=/dev/sda bs=4M status=progress conv=fsync
sync
```

`dd` erases the target. Replace `/dev/sda` with the whole device, not a partition.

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
