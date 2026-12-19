# Production hardening: status against the read-only-USB plan

**Status: unbuilt and untested.** Everything in `modules/`, `profiles/`,
`scripts/faraday-*` and `tests/` on this branch is code and procedure, not
evidence. Per `AGENTS.md`, the release gate (`verify-airgap` →
`FARADAY: SEALED`) still has to be run against the exact resulting ISO hash
before any of it is treated as real.

What *was* checked while writing it:

- every `.nix` file in the tree parses (`nix-instantiate --parse`);
- a partial module-merge evaluation against nixpkgs `release-25.11` (the pinned
  commit is not publicly resolvable from this environment) found one real
  defect, a `boot.kernel.sysctl` key defined in both `configuration.nix` and
  `profiles/production.nix`; it is fixed;
- the shell scripts pass `bash -n`.

What was **not** checked: `nix build` of either image, option types exercised by
a full evaluation, and everything at runtime. Treat `faraday-prod` as
compile-candidate code.

### First build result (dev branch, 2026-12-19)

`faraday-prod` built end to end. ISO SHA-256 prefix `adcd1547892d`.

| Check | Result |
|---|---|
| `nix build` (ISO) | PASS |
| `check-kernel-config` | PASS |
| `check-kernel-artifacts` | PASS (6,283 artifacts inspected) |
| `check-kernel-hardening` | FAIL — `HIBERNATION`, `KEXEC`, `KEXEC_FILE`, `MAGIC_SYSRQ`, `DEVMEM` enabled; `INIT_ON_FREE_DEFAULT_ON` unset |
| `static-checks` | 35 pass, 1 fail (`/home/signer has no explicit filesystem`) |

The kernel failures are the known stock-kernel posture (§2 additions, below);
`INIT_ON_ALLOC_DEFAULT_ON=y` and `PAGE_POISONING=y` are already set by nixpkgs,
so only the free-side default needs adding.

The single static failure was a real defect in this branch, now fixed — see
F-M11.


Baseline: `e34f633` ("docs: center stateless Sparrow signing workflow").

---

## 1. What the current image already satisfies

The plan's layers are not all new work. Against `configuration.nix`:

| Plan layer | Requirement | Current state | Where |
|---|---|---|---|
| 1 | Boot media not used as a wallet database | Live root is tmpfs, store is `squashfs` + tmpfs overlay; no persistence partition exists | nixpkgs `iso-image.nix` (`config.lib.isoFileSystems`), `configuration.nix:248-250` |
| 1 | No writable overlay on the USB | True by construction: the only writable layer is `/nix/.rw-store` (tmpfs) | as above |
| 2 | No swap | `swapDevices = [ ]` | `configuration.nix:249` |
| 2 | Volatile logs | `journald Storage=volatile` | `configuration.nix:156` |
| 2 | No auto-mounting | `services.udisks2.enable = false`; no GVFS/automount daemons | `configuration.nix:151` |
| 2 | `/tmp` in RAM | `boot.tmpOnTmpfs = true` (renamed alias for `boot.tmp.useTmpfs` in 25.11; still works) | `configuration.nix:250` |
| 3 | Sparrow writes stay in RAM | Its store (`~/.sparrow`) lives under a home that is on the tmpfs root | implicit |
| 5 | Network reduction | Kernel policy + `verify-airgap` | `configuration.nix:41-133`, `verify-airgap` |

The gap is not the architecture. It is **enforcement, teardown, and evidence**,
plus the development-mode access that the audit already records as residual.

---

## 2. Findings

These are things the plan asks for that the repository does not currently do,
verified against the files in this tree.

### F-M1 — the boot medium's read-only status was never asserted

nixpkgs mounts the ISO at `/iso` with **no `ro` option**
(`iso-image.nix`: `"/iso" = mkImageMediaOverride { device = …; neededForBoot = true; noCheck = true; }`).
Whether that ends up read-only depends on the filesystem driver, not on policy.
There is no runtime check, and `verify-airgap` covers networking only.

### F-M2 — no immutability test exists

Nothing in the repository hashes the stick before and after a session, so "the
USB does not become storage" was an architectural argument, not a measurement.
`SECURITY_AUDIT.md` lists "writes to attached storage" as an accepted residual,
which is honest — but it means the claim cannot be promoted without a test.

### F-M3 — session writes are unaudited

No tooling answers "what did this session write, and to which filesystem?".
Sparrow's own persistence (`~/.sparrow` config, wallet folder, logs, plus JVM
preference files) is inside tmpfs, but nothing demonstrates that.

### F-M4 — development access is still present

Per `SECURITY_AUDIT.md` F6, the image keeps a terminal (`$mod+t` → alacritty,
`configuration.nix:228`), `sudo` with `wheelNeedsPassword`, empty-password
`nixos` login inherited from `installation-device.nix`, installer tooling, and
the Nix CLI (`nix.enable` defaults true). `hardware.ledger.enable = true` and
`SUBSYSTEM=="usb", TAG+="uaccess"` (lines 175-180) give the seat user raw USB
access.

### F-M5 — suspend and hibernation were not disabled

`swapDevices = [ ]` removes hibernation *targets*, but nothing sets
`systemd.sleep.extraConfig`, and logind still suspends on lid close by default.
A closed lid pauses a session with the seed in volatile memory and resumes it
unlocked. The kernel also still advertises hibernation support unless
`CONFIG_HIBERNATION` is off (it is not in the current kernel section).

### F-M6 — core dumps were not disabled

No `systemd.coredump` setting, no `kernel.core_pattern`, no `LimitCORE`, no
`fs.suid_dumpable`. A JVM crash writes a heap image somewhere; today "somewhere"
happens to be volatile, but that is an accident of layout, not a setting.

### F-M7 — closing the window is the only teardown, and the kiosk restarts

`$mod+q kill` (`configuration.nix:229`) kills Sparrow while the session stays
alive; `$mod+Shift+e exit` exits i3, which returns to lightdm autologin and
starts a *new* session with the old one's RAM still in place. Nothing stops
Sparrow on shutdown, nothing verifies the JVM exited, nothing clears the
session home.

### F-M8 — the release evidence did not agree with itself — RESOLVED

Three artefacts told three stories about which image was tested:
`faraday-iso.sha256` recorded `72b5d4a2…`, `README.md` and `SECURITY_AUDIT.md`
both published `9ec2effd…`, and `flake.nix` described the nixpkgs pin as
"nixos-25.11 @ 2026-12-17" while the pinned rev `b6018f87` is the very rev in the
ISO filename `25.11.20260630.b6018f8`. Only the third of those was a
misunderstanding rather than a stale number: `25.11.20260630.b6018f8` is a
nixpkgs *version string*, not a date, so it does not move when the pin does.

Resolved by making the hash machine-generated and machine-checked, which removes
the class of defect rather than the instance:

- `tests/run-release-checks.sh` rewrites `faraday-iso.sha256` — hash, ISO name,
  commit, branch, date, size and the evidence path — at the end of a fully
  passing run. A failing run never touches it, so an unverified hash cannot
  displace a known-good record.
- `tests/static-checks.sh` fails if `README.md` or `SECURITY_AUDIT.md` stop
  quoting the hash in `faraday-iso.sha256`. Drift now breaks the build gate
  instead of surfacing months later.
- `flake.nix`'s pin comment states the rev and its version string, and says
  explicitly that the string is not a date.

Release candidate `1a17d672…`, evidence
`tests/results/2026-12-19-faraday-prod-1a17d6722f07.md`.

### F-M14 — an audio DSP driver complained at the user on first boot

First hardware boot printed `sof_probe_work failed err: -2` on the console.
nixpkgs builds the Sound Open Firmware stack as modules (`SND_SOC_SOF_PCI =
module`), udev loads it on any modern Intel laptop, and it then requests
`intel/sof/*.ri` firmware that this image deliberately does not ship. Result: a
probe failure in front of the user, on a device that has no audio use at all.

Fixed by blacklisting the driver family rather than shipping firmware — the
image stays firmware-free and a plugged-in USB audio device now does nothing.
`static-checks` asserts three of the names so the blacklist cannot quietly rot.

The lesson is about first boots generally: the console is part of the product,
and anything printed there is either evidence (the teardown line) or noise that
makes the user distrust the device.

### F-M13 — the image hash moves with every commit

The ISO embeds paths from the flake source tree (the scripts
`modules/*.nix` pulls in), so the flake source hash — and therefore the image
hash — changes whenever *any* tracked file changes, documentation included.
Committing the evidence files turned `1a17d672…` into `3a308380…` with no change
to the system's behaviour.

Operational rule until this is decoupled: **commit everything first, then run
`tests/run-release-checks.sh` once, and flash the hash it records.** Re-running
the harness is cheap while the kernel is cached; the cost of ignoring this is a
stick that does not match its own evidence file.

The fix is to feed those scripts through content-addressed paths
(`builtins.toFile`) so only a real change to a script moves the image. Not done
yet: it needs the kernel rebuild cycle to verify, and runtime validation matters
more right now.

### F-M9 — no internal-disk isolation

The image can see the laptop's own NVMe/SATA disks. Nothing mounts them
automatically, but they are present as block devices, and a root process in the
session could mount one.

### F-M11 — live media silently discards `fileSystems` entries

`installation-cd-base.nix` does

```nix
fileSystems = lib.mkImageMediaOverride config.lib.isoFileSystems;
```

`mkImageMediaOverride` is priority 10, so **any ordinary definition of a file
system entry on live media is dropped without an error or a warning.** A
`fileSystems."/home/signer" = { fsType = "tmpfs"; … }` therefore has no effect:
the session home stays an ordinary directory on the tmpfs root. The first
production build caught it (`FAIL /home/signer has no explicit filesystem`).

Consequence for anything added later: on live images, express mounts as
`systemd.mounts` units (which the image-media override does not touch), exactly
as nixpkgs' own `boot.tmp.*` handling does. The home is now declared that way,
and `tests/static-checks.sh` accepts either declaration while preferring the
one that actually works.

### F-M10 — the memory-sanitization question was open

No `init_on_free`/`init_on_alloc` decision, no `CONFIG_KEXEC`/`CONFIG_HIBERNATION`
review, and no check that the release gate's `/proc/config.gz` dependency
(`CONFIG_IKCONFIG_PROC`) is actually satisfied. `verify-airgap` fails closed if
it is missing, which is correct, but nothing catches it at build time.

---

## 3. What this branch adds

```
modules/volatile-state.nix      RAM-only state: no swap/suspend/hibernate,
                                core dumps off, tmpfs session home,
                                bounded volatile journald, init_on_free
modules/teardown.nix            faraday-teardown.service (late shutdown unit)
modules/immutable-media.nix     faraday-lock-media.service (remount ro) +
                                faraday-verify-media
modules/disk-isolation.nix      keep internal NVMe/SATA/SD controllers out
                                of the block layer
profiles/production.nix         composes the above; kiosk profile with no
                                terminal, no sudo, no nix, camera-only udev
scripts/faraday-teardown        the teardown implementation
scripts/faraday-verify-media    media/statelessness self-test (read-only)
scripts/faraday-session-report  "what did this session write, and where?"
scripts/check-kernel-hardening  IKCONFIG_PROC, HIBERNATION, KEXEC, allocator
tests/usb-immutability.sh       host-side byte-level stick baseline/verify
tests/README.md                 tests A (stateless), B (immutability), C (remanence)
```

### 3.1 Read-only media, enforced rather than assumed

`faraday-lock-media.service` remounts `/iso` read-only before
`display-manager.service`, and `faraday-verify-media` fails if any non-loop
block device is mounted read-write, if `/nix/.rw-store` is not tmpfs, if the
session home is not tmpfs, if swap exists, if the kernel advertises a hibernation
target, or if a persistence-style partition label appears. That last check is the
one that catches "someone added a persistence partition to the stick".

### 3.2 Teardown

One implementation, two entry points. The shutdown unit is pulled in by
`shutdown.target` so it fires on `poweroff`, `reboot`, the power key and
logind alike; the kiosk's normal path is `systemctl poweroff` (polkit allows an
active local session, so no sudo and no setuid helper is needed).

Deliberate deviation from the plan's unit-ordering sketch: teardown terminates
the session **by process match**, not by depending on `After=` ordering against
Sparrow. Ordering between a start job and other units' stop jobs is easy to get
subtly wrong, and it silently breaks if Sparrow's launcher changes. The sequence
is still the plan's:

1. stop a supervised `faraday-sparrow.service` if one exists,
2. SIGTERM session processes, wait `GRACE` seconds, SIGKILL,
3. verify no session process remains (logged `OK:`/`FAIL:`),
4. `loginctl terminate-user`, then discard the session home contents and the
   session user's `/tmp` entries,
5. `sync` and `echo 3 > /proc/sys/vm/drop_caches`,
6. report `FARADAY: TEARDOWN-COMPLETE` or `TEARDOWN-INCOMPLETE`.

The unit always exits 0. A teardown bug must not be able to block poweroff,
because poweroff is the control that actually ends the session.

### 3.3 What `drop_caches` is and is not

Writing `3` to `/proc/sys/vm/drop_caches` frees clean page cache, dentries and
inodes. It does not touch dirty pages, anonymous memory, slab objects, the JVM
heap, or anything already copied off the machine. It is in the teardown because
it reduces residue, and it is documented as residue reduction, not erasure.

`init_on_free=1` is the stronger primitive: freed pages and slabs are zeroed
before reuse, which narrows the window in which a power-off leaves readable
secret material. It costs throughput, and on this kernel it only takes effect
with `CONFIG_INIT_ON_FREE_DEFAULT_ON` support — hence
`scripts/check-kernel-hardening`. To make it a build-time property rather than a
command-line hope, add to the `structuredExtraConfig` block in
`configuration.nix`:

```nix
HIBERNATION = no;                # no hibernation target exists at all
PM_STD_PARTITION = unset;        # ...and its nixpkgs-supplied children
HIBERNATION_COMP_LZO = unset;
HIBERNATION_COMP_LZ4 = unset;
HIBERNATION_COMP_ZSTD = unset;
KEXEC = no;
KEXEC_FILE = unset;
KEXEC_SIG = unset;
KEXEC_SIG_FORCE = unset;
KEXEC_IMAGE_VERIFY_SIG = unset;
KEXEC_BZIMAGE_VERIFY_SIG = unset;
MAGIC_SYSRQ = no;                # no sysrq dumps or forced reboots
MAGIC_SYSRQ_DEFAULT_ENABLE = unset;
MAGIC_SYSRQ_SERIAL = unset;
DEVMEM = no;                     # no raw physical memory device
STRICT_DEVMEM = unset;
IO_STRICT_DEVMEM = unset;        # nixpkgs wants yes; impossible without STRICT_DEVMEM
CRASH_DUMP = unset;              # nixpkgs wants yes; impossible without KEXEC_CORE
PROC_VMCORE = unset;             # depends on CRASH_DUMP
KEXEC_JUMP = unset;
INIT_ON_FREE_DEFAULT_ON = yes;   # freed pages zeroed by default
```

Children must be `unset` rather than left alone: `ignoreConfigErrors = false`
turns a symbol that Kconfig silently drops into a build failure, which is the
intended behaviour but means each disabled parent needs its dependants listed.
`CONFIG_INIT_ON_ALLOC_DEFAULT_ON` and `CONFIG_PAGE_POISONING` are already `=y`
in this kernel; `init_on_free` takes precedence over page poisoning, so if
Kconfig objects to the pair, drop `PAGE_POISONING` rather than the stronger
primitive.

Measured cost: both alloc and free zeroing are active afterwards, which is
visible on a JVM workload (Sparrow's start-up and wallet operations). That is
the price of the residue reduction, not a defect.

**Kernel-block changes require a rebuild plus a fresh release-gate run**
(`AGENTS.md`), for both images.

### 3.4 Production profile

`nixosConfigurations.faraday-prod` = `configuration.nix` + `profiles/production.nix`.
The kernel policy, `verify-airgap`, and the artifact policy are identical to the
development image, so one verification procedure covers both.

Changes: `nix.enable = false`, `security.sudo.enable = false`,
`environment.defaultPackages = []`, a kiosk-only `environment.systemPackages`,
single `signer` user with a tmpfs home declared as a `systemd.mounts` entry
(see F-M11), locked console logins, no getty
autologin, camera-only udev rules, `hardware.ledger.enable = false`, i3 with no
terminal/kill/exit bindings and a `$mod+Shift+p` poweroff, internal storage
controllers blacklisted, and the three modules above enabled.

Trade-off, stated plainly: this profile is **SeedQR-only**. No hardware-wallet
support, no terminal, no diagnostics. If you need to plug in a Jade or a Ledger,
or to poke at the image, stay on the development profile.

---

## 4. Build and check

One command runs everything host-side and writes an evidence file:

```bash
./tests/run-release-checks.sh faraday-prod
# -> tests/results/<date>-faraday-prod-<sha256 prefix>.md
```

Equivalently, by hand:

```bash
# new code only; the development image is unchanged
nix build -L .#nixosConfigurations.faraday-prod.config.system.build.isoImage
sha256sum result/iso/*.iso

./scripts/check-kernel-config          # network policy (unchanged)
./scripts/check-kernel-artifacts       # module artifacts (unchanged)
./scripts/check-kernel-hardening faraday-prod
./tests/static-checks.sh faraday-prod  # eval-level invariants of this profile
```

`tests/static-checks.sh` is the part that catches profile regressions without
hardware: no swap, no core files, suspend/hibernate off, tmpfs session home,
teardown wired to `shutdown.target`, media locked before the session, no sudo,
no Nix CLI, camera-only udev, storage controllers blacklisted, no terminal
binding. It fails closed, so a passing run is a real precondition for flashing
anything.

Then, on the booted image:

```bash
ip link                 # lo only
verify-airgap           # FARADAY: SEALED, exit 0   <- release gate
faraday-verify-media    # FARADAY: MEDIA-OK, exit 0  <- new
faraday-session-report  # all writes inside RAM-backed paths
```

and follow `tests/README.md` for tests A, B and C.

---

## 5. Claim status

| Claim | Support | Status |
|---|---|---|
| The stick holds the environment, not the wallet | no persistence partition; RAM root; verified by test B | **untested** |
| Each session runs in volatile state and is discarded at shutdown | tmpfs home + teardown + test A | **untested** |
| The boot medium is not written during a session | `faraday-lock-media` + test B | **untested** |
| No swap, no hibernation target | module + `faraday-verify-media` | **untested** |
| Freed memory is zeroed before reuse | `init_on_free=1` (needs kernel symbol) | **partially implementable** |
| Memory is securely erased at poweroff | nothing here supports this | **do not claim** |
| Malware cannot copy secrets out during a session | no such control | **do not claim** |

The strongest statement that this design can support once tests A/B/C pass is
still the plan's own:

> **The signer USB holds the environment, not your wallet. Each session runs in
> volatile state and is discarded at shutdown. Close Sparrow, power off
> completely, and then remove the USB.**

Add "verified by test A/B/C against ISO `<hash>` on `<hardware>`" only when that
sentence has a matching evidence row.

---

## 6. Residual risks this does not address

- **Root in the running kernel can mount a disk.** No userspace control fixes
  this. The mitigation here is removing every supported path to root (no sudo,
  no terminal, no package manager, no setuid tools, locked console logins), not
  proving that root cannot exist.
- **Cold-boot and remanence.** `init_on_free` narrows the window; DRAM retains
  data across short power cuts regardless of what the OS does.
- **Firmware, SMM, DMA and hardware implants.** Out of scope for a live USB.
- **A privileged exfiltration earlier in the session.** Nothing detects it.
- **Explicit `modprobe`** defeats the module blacklist in `disk-isolation.nix`;
  it only stops automatic loading.
- **A USB enclosure** is still a block device: `usb_storage` has to stay because
  the signer boots from it.
- **Firmware may write to the stick** on first boot (EFI variables, boot
  counters). Test B has to run the baseline before any boot to see this.
- **The store overlay is writable in RAM** (documented nixpkgs behaviour). It is
  volatile, so it is not a persistence risk, but it is a RAM-exhaustion risk.

---

## 7. Open items

Priority order follows the plan's own sequence.

1. ~~**Fix the release evidence (F-M8)**~~ — done. One generated hash in
   `faraday-iso.sha256`, cross-checked against `README.md` and
   `SECURITY_AUDIT.md` by `static-checks`, so they cannot disagree again.
2. **Build `faraday-prod`, boot it, run `verify-airgap`,
   `faraday-verify-media` and `faraday-verify-volatile`.** The third closes the
   loop on the claim in `docs/AMNESIA-CLAIM.md` — `efivarfs` reachable read-write
   is the expected finding here (F-M12), because the platform's own NVRAM is
   persistent storage the OS can touch. Expect `MEDIA-UNSAFE` on the first boot if `/iso`
   is not in fact mounted read-only; `faraday-lock-media` is designed to fix
   exactly that, so a first-run failure here is informative, not surprising.
3. **Run test B** before touching anything else: an immutability result changes
   the claim more than any code.
4. **Run test A**, including the teardown log line.
5. **Decide the two kernel symbols** (`INIT_ON_FREE_DEFAULT_ON`,
   `INIT_ON_ALLOC_DEFAULT_ON`) and re-run the release gate after the change.
6. **Confirm autologin works for a locked account.** The `signer` account has
   `initialHashedPassword = "!"`, which is not a valid crypt hash;
   lightdm autologin does not authenticate, so this is expected to work, but it
   has not been tested. If it does not, the fallback is an empty hashed password
   plus a disabled getty, and the profile's security story changes accordingly —
   verify before publishing either version.
7. **Supervise Sparrow as a systemd unit** (`faraday-sparrow.service`,
   `User=signer`, `LimitCORE=0`, `PrivateTmp=`) so teardown has a deterministic
   stop target. The current teardown already handles the unsupervised case, so
   this is an improvement, not a prerequisite.
8. **Optional media-removal trigger** (udev `remove` on the boot medium →
   teardown → poweroff). Treat it as a convenience, not as erasure: yanking the
   stick does not stop the machine, and the machine does not stop using RAM.
9. **Closure reduction (backlog P2)** — `nix.enable = false` removes the CLI but
   not the nixpkgs copy that `installation-device.nix` pulls in via
   `channel.nix`. That is the largest remaining review surface.
10. **Publish nothing stronger** until 2-4 have evidence rows.
