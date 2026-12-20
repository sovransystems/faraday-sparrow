# Security

What this is for, what it claims, what has been checked, and what none of that
proves.

## What it is for

You sign Bitcoin transactions with Sparrow. The machine you sign on is also the
machine you browse on, and you do not trust that OS with your keys: commodity
malware that looks for wallet files and seed phrases is enough to lose a wallet.

The answer here is not a second device. Sign on the same machine, booted from a
USB stick you built and hashed yourself, with the untrusted OS not running, no
network stack, and nothing written to persistent storage. While the signer runs,
compromised software has no process, no view of your disk, and no network path.
Nothing waits on the signer for that OS to come back.

An ordinary laptop, a stick, Sparrow, and your own seed backup. That is the whole
product.

## The claim

> After Faraday Sparrow is powered off, the only writable persistent medium in the
> machine is the boot stick, and that stick is byte-identical to the image that was
> built, hashed and flashed.

This is a claim about **storage**, and it says nothing about memory. The seed
passes through a JVM heap, the page cache and DRAM; a warm reboot does not scrub
DRAM, and that is why the operating rule is power off and then unplug, not reboot.

Six clauses back the claim. Each has a gate that measures it, and each can be
falsified by a single observation.

1. The only persistent block device reachable is the boot stick. Checked by
   `faraday-verify-volatile` against `/sys/block`.
2. Every mount is RAM-backed, read-only, or the read-only ISO. Same gate, from
   `/proc/mounts`.
3. No swap and no hibernation target. Same gate, plus the kernel configuration
   check.
4. The stick is unchanged by a full session. Measured by test B, a whole-device
   SHA-256 before and after.
5. The image under test is the verified one. `faraday-iso.sha256`, checked on the
   host before `dd`.
6. Session state does not survive a reboot. Test A: no wallet, no files older than
   the current boot.

Clause 4 is the one that matters most. Clauses 1–3 say nothing *should* be
written; only clause 4 measures that nothing *was*.

## What the machine tells you

On the production image the gates run before any wallet can open and print three
lines:

```text
  air gap      SEALED       no network drivers, no radios, no network daemons
  boot USB     READ-ONLY    booted from the stick, mounted read-only, no writable overlay
  storage      CLEAN        no other disk visible, no swap, no hibernate
```

There is nothing to type. A failed gate refuses to open Sparrow and prints the
reason it failed, rather than the bare word `FAILED`.

What these lines do not say is the thing people assume they say. `READ-ONLY` is a
mount flag; a tampered image mounts read-only just as happily. No gate on this
machine can prove the stick holds the bytes you built, because the reference value
cannot live on the stick being checked. That comparison is yours, on the host,
before flashing. There is an opt-in digest (`faraday.verify=1` at the boot menu)
that prints a hash of the ISO region for exactly that comparison, and it is
deliberately not a verdict word.

## What was checked

Host-side, for the image named in `faraday-iso.sha256`: the generated kernel
configuration matches a written network policy with `ignoreConfigErrors = false`;
6,286 kernel module artifacts were inspected against that policy, 47 relations,
and nothing prohibited was found; the requested hardening symbols and sysctls are
present; and 43 profile invariants hold, including the ordering that puts the boot
gates before the graphical session.

In QEMU, on a running system: the three verdicts above, and the wallet opening
after them.

## What was not checked

Nothing has run on the target hardware. Tests A and B, the camera, SeedQR import
and QR signing are unrun. The squashfs and initrd payload inspection on record
(`9ec2effd…`, 79 artifacts) was done on an older image and not repeated.

## What none of that proves

The image passed every host-side check while being unable to start a wallet. The
production profile had replaced NixOS's core package set, so the graphical session
inherited a PATH without `mkdir`; the session died before it drew anything. Two of
the three boot gates were also never running: their wrappers executed a store path
that was not executable, so they exited 127 and reported `FAILED` with no reason.

Both were found by booting the image and reading the screen. A configuration,
artifact or static evaluation starts no process, so none of them can see either
problem. The boot gates describe the kernel and the media; they do not describe
whether the product runs.

Three reports now exist so the next failure is not silent: the boot block prints
the failing gate's own log line, the display manager reports its journal if it
fails to start, and a watchdog reports a session that never appears.

## Decisions

**Verified boot: not implemented, deliberately.** It checks that each stage of the
boot chain is signed by a key the firmware trusts. That is the right tool when you
cannot trust the machine's firmware or bootloader. It does not answer this
project's question — is the stick in my hand the image I built? — because an
attacker who swaps the stick can swap it for anything, signed or not. The control
that does answer it costs nothing: check the hash before flashing, and keep
physical control of the stick.

**No dedicated hardware.** A hardware wallet is the better answer if you want a
device with no operating system to speak of. It is a worse answer if you want
Sparrow's transaction review on a real screen using a laptop you already own.

**Another tool may fit you better.** SeedSigner for a cheap dedicated device,
Goldfish for a card-based workflow, Tails with Sparrow if you want a general
amnesic desktop with networking, `airgapped-nixos` for a different NixOS
enforcement model. These are orientation, not endorsements.

## Remaining risks

BadUSB, or any other code running as root on the signer. A stick swapped before you
boot it without checking its hash. X11 letting local processes see each other's
windows and input. Compromised build inputs or build hosts. Firmware and hardware
implants. Someone watching the screen, the seed, or the QR codes. Writes to
attached storage, and the limits of erasure after power-off.

## Operating rules

1. Build or obtain an image from a source you trust, record its hash, and check it
   again before `dd`.
2. Keep physical custody of the stick. Treat one you did not flash as untrusted.
3. Import only a SeedQR you created. Keep the screen and the card private.
4. Review recipients, amounts and fees on the signer, not only on the coordinator.
5. Power off, then unplug. Never unplug or reset mid-session and call it done.

## What a release needs

1. A source commit and a lock-file review.
2. Passing kernel configuration and artifact checks.
3. The ISO hash, and payload inspection of the image actually shipped.
4. QEMU results tied to that hash, including the wallet opening.
5. On the intended hardware: boot, the pre-flight block photographed, camera,
   SeedQR import, signing, teardown, `usb-immutability.sh verify`, and a second
   boot that comes up empty.

Until item 5 exists for an image, that image is a candidate and not a release, and
`README.md` says so.
