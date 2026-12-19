# The amnesia claim

One sentence, then exactly what backs it and what it does not cover. Publish
nothing stronger than this, and publish nothing weaker than what the gates show.

## The claim

> After Faraday Sparrow is powered off, the only writable persistent medium in
> the machine is the boot stick. That stick is byte-identical to the image that
> was built, hashed and flashed — so the machine holds nothing that was not in
> the verified ISO.

See `THREAT-MODEL.md` for the threat this is aimed at. Notice what the
sentence above is about: **storage**. It says nothing about memory
contents, and that is deliberate — see "Not claimed" below.

## Who this is for

Faraday Sparrow is built for ordinary use: someone who wants a signer that does
not keep their keys on a device that gets lost, stolen, sold, or borrowed. The
threat model is the ordinary one —

| Protected against | Not protected against |
|---|---|
| Someone who finds or steals the machine or the stick | Someone using the machine while you are sitting at it |
| Someone who borrows the laptop later and looks around | Malware already running in your regular OS |
| Resale, repairs, a desk drawer, a house move | Targeted physical memory forensics |
| Malware that waits and reads storage afterwards | A compromised image you did not hash |

That second column is not a to-do list. It is the honest boundary, and it is why
the claim is about storage.

The same shape as Goldfish's "unplug it and it holds nothing" rests on hardware
that makes it cheap: a microcontroller with no filesystem, no flash writes at
runtime, and very little RAM. Faraday is an x86 machine running NixOS from a
stick, so the storage half of that claim transfers exactly, and the memory half
does not — the seed passes through a JVM heap, the page cache and DRAM. Goldfish
does not claim DRAM erasure either; it simply has far less of it to worry about.

## Clause by clause

| # | Clause | Evidence | Gate |
|---|---|---|---|
| 1 | The only persistent block device reachable is the boot medium | `/sys/block` contains nothing but the stick (and loop devices) | `faraday-verify-volatile` |
| 2 | Every mount is RAM-backed, or read-only, or the read-only ISO | `/proc/mounts` classified by type and options | `faraday-verify-volatile` |
| 3 | No swap, no hibernate target | `/proc/swaps`, `/sys/power/state`, kernel config | `faraday-verify-volatile` + `check-kernel-hardening` |
| 4 | The stick is unchanged by a full session | whole-device SHA-256, before vs after | test B (`tests/usb-immutability.sh`) |
| 5 | The image under test is the verified one | `faraday-iso.sha256`, checked before `dd` | harness + `static-checks` |
| 6 | Session state does not survive a reboot | wallet list empty, no old files, fresh session home | test A |

Clause 4 is the load-bearing one: 1–3 say nothing *should* be written, 4
measures that nothing *was*. Without it the claim is a configuration statement,
which is what this project exists to stop relying on.

## A normal session

1. Plug in the verified stick and boot it.
2. Read three lines on the boot screen: `air gap SEALED`, `boot USB READ-ONLY`,
   `storage CLEAN`. Nothing to type: a failed gate refuses to open Sparrow and
   says so in one sentence.

   One limit is worth knowing. These lines describe the machine's *state*: the
   stick is mounted read-only and is what it booted from, no network hardware is
   in the kernel, and nothing else persistent is reachable. They cannot prove
   "this is the exact image you hashed", because any value the machine could
   compare against would be stored on the same stick it is verifying. Provenance
   comes from the hash you checked before flashing, which is why that step is not
   optional.
3. Import your seed, sign, close Sparrow.
4. Shut down, wait for the machine to power off, unplug the stick.

That is it. The stick is read-only and the machine has nowhere to write, so a
normal session needs no special handling and no cleanup ritual. If you have
confirmed the hash and the gates came back clean, you are done.

Shut down rather than reboot, because a reboot does not clear memory and the
next OS would start with this session's memory still in it. That is worth
knowing; it is also not a reason to handle the machine differently.

## Not claimed

- **RAM contents after power-off.** Cold-boot and warm-reboot attacks can recover
  DRAM. `init_on_free=1` narrows the window; `drop_caches` is not a wipe; no
  amount of in-process NULLing proves anything across JVM, kernel and firmware.
- **Platform NVRAM.** If `efivarfs` is mounted writable, the firmware's variable
  store is reachable (clause 2 fails, F-M12). Firmware may also write to it, and
  to the stick's GPT, on its own initiative.
- **Firmware-internal storage.** Management engine and embedded controller state
  is not addressable, not measurable from inside, and not covered by any gate
  here. Treat it as out of scope, not as absent.
- **Unplugging while running.** v1 requires close Sparrow → shut down fully →
  remove the stick. A yanked cable ends the session; it does not perform the
  teardown, and it is not a claim.
- **Physical access during the session**, DMA-capable peripherals, or a modified
  image. The chain starts at a hash you checked.

## Appendix — if you are a high-risk user

Only relevant if you believe someone is targeting *you*: a compromised regular
OS, physical access to your machine at known times, or an amount you cannot
afford to lose. Ordinary users can stop reading at the previous section.

### The session boundary

The claim is about what exists after power-off, so the boundary between sessions
is part of the claim, not an operational detail:

1. Plug in the verified stick and boot it. Verify the hash **before** the
   session, never after.
2. Run the boot gates, import the seed, sign.
3. Close Sparrow, shut down fully, confirm `FARADAY: TEARDOWN-COMPLETE`.
4. **Power off, then unplug.** Unplugging while running ends the session without
   running the teardown, so nothing you rely on has happened.
5. Boot the next OS.

Step 4 has to be a power-off rather than a reset, and the reason is specific to
this design. A warm reboot does not clear DRAM — POST does not scrub it — so a
machine that reboots straight from the signer into its regular OS comes up with
the signer's memory still physically present. If that OS is compromised it can
read what the session left, and no amount of read-only media or blacklisted
controllers helps. Power removal is the only thing in the chain that ends the
residency, which is why "unplug" is the operative word in the claim.

The disk your regular OS boots from is where a leak would land, and clause 1 is
what rules it out: the signer must not be able to see that disk at all, not
merely decline to mount it. `faraday-verify-volatile` measures that.

## What would falsify it

Any one of these, observed once, breaks the claim as written:

- a writable non-RAM filesystem mounted (clause 2)
- a block device other than the boot stick visible (clause 1)
- swap active, or `disk` in `/sys/power/state` (clause 3)
- a changed chunk inside the stick's partitions across a session (clause 4)
- a wallet, or a file older than the current boot, present after reboot (clause 6)

Record the observation in `tests/results/` with the ISO hash and hardware, then
either fix the cause or weaken the sentence. Do not adjust the sentence quietly.
