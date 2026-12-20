# The production profile

`configuration.nix` is the development image: terminal, password-protected `sudo`,
hardware-wallet support, a `nixos` login. It exists to build and debug, and it is
not a security boundary.

The production image layers `profiles/production.nix` on top of the same kernel
policy:

```bash
nix build -L .#nixosConfigurations.faraday-prod.config.system.build.isoImage
```

## What it changes

No terminal and no way to open one: no getty, no console autologin, no terminal
binding in the window manager, no shell in the image's package set. No package
manager, no `sudo`, no installer tooling. A single session user with a RAM-backed
home and a locked console password, reached only by graphical autologin.

Device permissions are narrowed to the camera. Internal SATA and NVMe controllers
are kept out of the kernel's block layer, so the disks your regular OS uses are not
merely unmounted but not present. The boot medium is remounted read-only before the
session starts, and a teardown runs at shutdown.

Three boot gates run before the window manager is allowed to start: air gap, boot
media and storage. Their verdicts are the first thing on the screen, and a failed
gate keeps Sparrow closed.

Two tools come with it, usable from the development image and from a normal shell:

```bash
faraday-verify-media      # expect FARADAY: MEDIA-OK
faraday-session-report    # what this session wrote, and where
```

## What the pieces mean

**Read-only media.** The medium is mounted read-only at boot and locked again
before the session, and `faraday-verify-media` reads `/proc/mounts` to say so. A
read-only mount does not prove the bytes are the ones you flashed; it proves
nothing on the stick is writable while the session runs.

**Storage isolation.** Blacklisting the storage controllers is what makes clause 1
of the security claim measurable: `faraday-verify-volatile` lists `/sys/block`,
and the internal disk must not be in it.

**Teardown.** Runs as part of the shutdown transaction, not on window close. It
ends the session, clears the session home and the session's temporary files, and
drops clean caches. `drop_caches` is worth being precise about: it frees clean page
cache, dentries and inodes, and it is not a wipe. Dirty pages, anonymous memory and
anything already copied elsewhere are unaffected. It reduces what is left sitting
in RAM at power-off; power removal is what ends residency.

**Boot gates.** `verify-airgap`, `faraday-verify-media` and
`faraday-verify-volatile` are ordinary scripts, run by a service ordered after the
media is locked and before `display-manager`. They write their verdicts to the
console and a status file the kiosk wrapper checks. Any status other than `OK`
keeps Sparrow closed.

## Things that bite

**The live image discards `fileSystems` entries it cannot mount.** A mount that
exists in the configuration and not on the stick is silently skipped, not an error.
Do not rely on `fileSystems` alone to keep a disk out of reach; the block-layer
isolation is what does that job.

**The core package set matters.** `environment.systemPackages = mkForce [...]`
replaces NixOS's `corePackages ++ defaultPackages`, and the core set is what puts
`mkdir`, `find`, `grep`, `sed`, `gzip`, `procps` and `util-linux` on the PATH the
graphical session inherits. Replacing it with an app list produces a session that
cannot start. The profile now keeps the core set and adds to it.

**Deleting the image hash from prose is on purpose.** `faraday-iso.sha256` is the
only authoritative copy. A second copy in Markdown goes stale at the first commit.

## Known gaps

The image is pinned to a nixpkgs release from June 2026, and NixOS prints an
end-of-support notice on the boot screen. Updating the pin is a deliberate change:
rebuild, re-run the kernel policy and artifact checks, and record new evidence.

Two boot-time messages are leftovers of the installer base rather than anything the
profile wants: `unpacking the NixOS/Nixpkgs sources` and `the build users group
'nixbld' has no members`. Neither breaks anything; both are noise on a screen that
should only carry evidence.
