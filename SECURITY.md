# Security

## Claim

> After Faraday Sparrow is powered off, the only writable persistent medium in the
> machine is the boot stick, and that stick is byte-identical to the image that was
> built, hashed and flashed.

The claim covers storage, not memory. The seed passes through a JVM heap, the page
cache and DRAM; a warm reboot does not clear DRAM. Sessions end with a power-off.

## Clauses

| # | Clause | Gate |
|---|---|---|
| 1 | Only persistent block device reachable is the boot stick | `faraday-verify-volatile` (`/sys/block`) |
| 2 | Every mount is RAM-backed, read-only, or the read-only ISO | same gate (`/proc/mounts`) |
| 3 | No swap, no hibernation target | same gate, plus kernel config check |
| 4 | The stick is unchanged by a session | test B, whole-device SHA-256 |
| 5 | The image under test is the verified one | `faraday-iso.sha256`, checked before `dd` |
| 6 | Session state does not survive a reboot | test A |

Clauses 1–3 state nothing should be written. Clause 4 measures that nothing was.

## Boot gates

```text
  air gap      SEALED       no network drivers, no radios, no network daemons
  boot USB     READ-ONLY    booted from the stick, mounted read-only, no writable overlay
  storage      CLEAN        no other disk visible, no swap, no hibernate
```

Gates run before any wallet opens. A status other than `OK` keeps Sparrow closed and
prints the failing gate's log line.

Firmware variables are persistent too. On UEFI the OS reaches them through
`efivarfs`, which is mounted at `/sys/firmware/efi/efivars`. `faraday-close-nvram`
unmounts it before the gates run, and the storage gate reports it if it is mounted,
so clause 2 holds on UEFI machines and not only on legacy ones. Nothing in the image
writes EFI variables, and nothing needs to read them once the kernel has started.

`READ-ONLY` is a mount flag. A modified image mounts read-only as readily as the
original. No gate can compare the stick with a reference, because the reference
would live on the stick; that comparison happens on the host against
`faraday-iso.sha256` before flashing. `faraday.verify=1` at the boot menu prints a
hash of the ISO region for it.

## Repository

The canonical repository is `https://github.com/sovransystems/faraday-sparrow`.
Write access is held by the account that administers it, so a change to the
source is authenticated by that account and not by the release key. Mirrors may
lag. The commit named in `faraday-iso.sha256` identifies the source the image was
built from, and that commit is what to fetch and compare.

## Evidence

Checked for the image in `faraday-iso.sha256`:

- kernel configuration matches the written network policy, `ignoreConfigErrors = false`
- 6,535 kernel module artifacts inspected, 47 relations, none prohibited
- hardening symbols and sysctls present
- 43 profile invariants, including boot gate ordering

In QEMU, for the image named in `faraday-iso.sha256`: three verdicts above,
Sparrow opened on the wallet view in offline mode, with no first-run prompt.

Not checked: target hardware; tests A and B; camera, SeedQR import, QR signing;
payload inspection of this image (the one on record is `9ec2effd…`, 79 artifacts).

These checks evaluate configuration and inspect the build. They start no processes,
so they describe the kernel and the media, not whether a session runs. The wallet
opening is checked by booting the image.

## Scope

Not addressed:

- verified boot — attests boot stage signatures, not that the stick is the image you
  built
- hardware wallets — a different device class
- BadUSB and any code running as root on the signer
- X11 local-process visibility
- build hosts, firmware, hardware implants
- observation of screen, seed or QR codes
- erasure after power-off

## Rules

1. Check the ISO hash before `dd`.
2. Keep custody of the stick; treat one you did not flash as untrusted.
3. Import only a SeedQR you created.
4. Review recipients, amounts and fees on the signer.
5. Power off, then unplug.

## Release criteria

1. Source commit and lock-file review.
2. Kernel configuration, artifact and hardening checks pass.
3. ISO hash, plus payload inspection of the shipped image.
4. QEMU results tied to that hash, including the wallet opening.
5. Hardware: boot, pre-flight photographed, camera, SeedQR import, signing,
   teardown, `usb-immutability.sh verify`, second boot empty.

A published hash shows a download arrived intact. It does not show provenance, which
needs a reproducible build; the build is not claimed reproducible.
