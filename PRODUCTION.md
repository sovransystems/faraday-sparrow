# Production image

```bash
nix build -L .#nixosConfigurations.faraday-prod.config.system.build.isoImage
```

`configuration.nix` builds the development image: terminal, `sudo` with password,
hardware-wallet support, `nixos` login. `profiles/production.nix` builds the release
image on the same kernel policy.

## Changes

- no terminal: no getty, no console autologin, no terminal binding, no shell packaged
- no package manager, no `sudo`, no installer tooling
- one session user, RAM-backed home, locked console password, graphical autologin only
- device permissions narrowed to the camera
- internal SATA and NVMe controllers kept out of the kernel block layer: their drivers are not staged in the initrd and are blacklisted at runtime, and the storage gate reports any disk that appears regardless
- boot medium mounted read-only and re-locked before the session
- teardown unit runs during shutdown
- boot gates run before the display manager, and the report is held on the console for eight seconds so the verdicts can be read

## Tools

```bash
faraday-verify-media      # expect FARADAY: MEDIA-OK
faraday-session-report    # what this session wrote, and where
```

## Notes

- Read-only media: nothing on the stick is writable during the session. It does not
  verify the bytes.
- Storage isolation: `faraday-verify-volatile` reads `/sys/block`; an internal disk
  must not appear.
- Teardown clears the session home and its temporary files and drops clean caches.
  `drop_caches` is not a wipe; power removal ends memory residency.
- The live image silently discards `fileSystems` entries it cannot mount. Block-layer
  isolation, not `fileSystems`, keeps internal disks out of reach.
- `environment.systemPackages = mkForce [...]` replaces NixOS's
  `corePackages ++ defaultPackages`. The core set supplies `mkdir`, `find`, `grep`,
  `sed`, `gzip`, `procps` and `util-linux` on the session PATH.
- The image hash is not repeated in prose; `faraday-iso.sha256` is authoritative.

## Gaps

- nixpkgs pinned to NixOS 26.11 (rev 278fc098). Updating requires a rebuild, the kernel
  and artifact checks re-run, and new evidence.
- Installer-base messages remain at boot: `unpacking the NixOS/Nixpkgs sources`,
  `the build users group 'nixbld' has no members`. No functional effect.
