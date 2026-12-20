# Release check — faraday-prod

| Field | Value |
|---|---|
| Timestamp (UTC) | 2026-12-20T22:56:04Z |
| Branch | dev |
| Commit | bd20fe1 |
| Uncommitted files | 0 |
| Host | Linux 7.3.9 x86_64 |
| Configuration | faraday-prod |
| ISO | nixos-minimal-faraday-prod-x86_64-linux.iso |
| ISO size | 1.4G |
| ISO SHA-256 | `3ba49481a5cbd9d76689458db1cf587129a6c51fb53a0b296c61d85ba7dea4b8` |

## Checks

| Check | Result |
|---|---|
| nix build | PASS |
| check-kernel-config | PASS |
| check-kernel-artifacts | PASS |
| check-kernel-hardening | PASS |
| static-checks | PASS |

## Output

### nix build — output

```text
evaluation warning: 'system' has been renamed to/replaced by 'stdenv.hostPlatform.system'
```

### check-kernel-config — PASS

```text
Building the Faraday kernel configuration for faraday-prod (not the kernel)...
PASS: generated kernel configuration satisfies the network policy
```

### check-kernel-artifacts — PASS

```text
Module output: /nix/store/lnbwj765692w5bl0sizxlq5kfcizlmds-linux-6.18.69-modules
Policy symbols classified: 45
Module artifacts inspected: 6535
PASS: no mapped direct or shared module artifacts were found.
Coverage: all policy symbols classified; 47 artifact relations checked.
LIMIT: parent/legacy symbols and built-in objects require the Kconfig policy check.
LIMIT: this module output check does not prove what a particular ISO contains.
```

### check-kernel-hardening — PASS

```text
Building the faraday-prod kernel configuration (not the kernel)...
Required:
  PASS  CONFIG_IKCONFIG=y  (kernel configuration must be readable at build time)
  PASS  CONFIG_IKCONFIG_PROC=y  (/proc/config.gz — verify-airgap depends on it)
  PASS  CONFIG_HIBERNATION disabled  (no hibernation target may exist)
  PASS  CONFIG_KEXEC disabled  (no kexec image loading)
  PASS  CONFIG_KEXEC_FILE disabled  (no kexec image loading)
  PASS  CONFIG_DEVKMEM disabled  (no legacy /dev/kmem)
  PASS  CONFIG_MAGIC_SYSRQ disabled  (no sysrq-triggered memory dumps)
  PASS  CONFIG_DEVMEM disabled  (no raw /dev/mem access)
Recommended (cold-boot and allocator hardening):
  OK    CONFIG_RANDOMIZE_BASE=y  (KASLR)
  OK    CONFIG_STRICT_KERNEL_RWX=y  (no writable kernel text)
  OK    CONFIG_STRICT_MODULE_RWX=y  (no writable module text)
  OK    CONFIG_STACKPROTECTOR_STRONG=y  (stack canaries)
  OK    CONFIG_FORTIFY_SOURCE=y  (fortified string functions)
  OK    CONFIG_SLAB_FREELIST_RANDOM=y  (slab freelist randomization)
  OK    CONFIG_SLAB_FREELIST_HARDENED=y  (slab freelist hardening)
  OK    CONFIG_INIT_ON_FREE_DEFAULT_ON=y  (freed pages zeroed (init_on_free=1 boot param))
  OK    CONFIG_INIT_ON_ALLOC_DEFAULT_ON=y  (allocated pages zeroed (costs throughput))
  OK    CONFIG_PAGE_POISONING=y  (page poisoning support)
PASS: required kernel hardening symbols are satisfied
```

### static-checks — PASS

```text
Static invariants for faraday-prod
==========================
evaluation warning: 'system' has been renamed to/replaced by 'stdenv.hostPlatform.system'
evaluation warning: 'system' has been renamed to/replaced by 'stdenv.hostPlatform.system'
  PASS  no swap devices
  PASS  systemd-coredump disabled
  PASS  DefaultLimitCORE is 0 (no core files)
  PASS  sleep: AllowSuspend=no
  PASS  sleep: AllowHibernation=no
  PASS  sleep: AllowSuspendThenHibernate=no
  PASS  sleep: AllowHybridSleep=no
  PASS  power key powers off (teardown path)
  PASS  logind HandleLidSwitch=ignore
  PASS  logind HandleLidSwitchExternalPower=ignore
  PASS  logind HandleLidSwitchDocked=ignore
  PASS  logind HandleSuspendKey=ignore
  PASS  journald is volatile
  PASS  /home/signer is a dedicated tmpfs
  PASS  signer home is /home/signer
  PASS  signer password locked
  PASS  nixos password locked
  PASS  no getty autologin
  PASS  faraday-teardown wanted by shutdown.target
  PASS  faraday-teardown ordered before shutdown.target
  PASS  faraday-lock-media is enabled
  PASS  media is locked read-only before the session starts
  PASS  sudo disabled
  PASS  Nix CLI/daemon disabled
  PASS  hardware wallet (ledger) support disabled
  PASS  no blanket USB uaccess rule
  PASS  camera udev rule present
  PASS  internal storage controller blacklisted: nvme
  PASS  internal storage controller blacklisted: ahci
  PASS  audio driver blacklisted: snd_hda_intel
  PASS  audio driver blacklisted: snd_sof_pci
  PASS  audio driver blacklisted: snd_usb_audio
  PASS  no terminal in the image
  PASS  i3 config has no terminal binding
  PASS  i3 config has no kill/exit binding
  PASS  i3 config binds a poweroff (teardown entry point)
  PASS  air gap, media and storage gates run at boot
  PASS  pre-flight is ordered before the session can start
  PASS  pre-flight runs after the boot medium is locked read-only
  PASS  noresume kernel parameter present
  PASS  init_on_free=1 kernel parameter present
  PASS  fs.suid_dumpable=0
  PASS  shell wrappers interpolate their script text with readFile
==========================
  STATIC: OK (43 checks)
```

## Still unproven by this file

Everything here is host-side and static. It says nothing about runtime
behaviour. The remaining gates are, in order:

1. Flash this exact ISO hash and run `verify-airgap` → `FARADAY: SEALED`.
2. Run `faraday-verify-media` → `FARADAY: MEDIA-OK`.
3. Run test B (USB immutability) — see TESTING.md.
4. Run test A (stateless reboot), including `FARADAY: TEARDOWN-COMPLETE`.
5. Record the results in tests/results/ and update the status in README.md.
