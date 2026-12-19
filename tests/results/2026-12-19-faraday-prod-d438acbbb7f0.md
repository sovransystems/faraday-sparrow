# Release check — faraday-prod

| Field | Value |
|---|---|
| Timestamp (UTC) | 2026-12-19T23:06:56Z |
| Branch | dev |
| Commit | f37fc67 |
| Uncommitted files | 0 |
| Host | Linux 7.3.9 x86_64 |
| Configuration | faraday-prod |
| ISO | nixos-minimal-25.11.20260630.b6018f8-x86_64-linux.iso |
| ISO size | 1.3G |
| ISO SHA-256 | `d438acbbb7f03197812e9a87372e4f113b6f62083830f5d912fda10c1d034a18` |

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
nixos-minimal>  duplicates are removed
nixos-minimal> Filesystem size 1267553.71 Kbytes (1237.85 Mbytes)
nixos-minimal>  35.59% of uncompressed filesystem size (3561054.02 Kbytes)
nixos-minimal> Inode table size 1363598 bytes (1331.64 Kbytes)
nixos-minimal>  18.28% of uncompressed inode table size (7461422 bytes)
nixos-minimal> Directory table size 1632490 bytes (1594.23 Kbytes)
nixos-minimal>  34.57% of uncompressed directory table size (4721977 bytes)
nixos-minimal> Number of duplicate files found 5391
nixos-minimal> Number of inodes 181229
nixos-minimal> Number of files 105004
nixos-minimal> Number of fragments 1193
nixos-minimal> Number of symbolic links 27511
nixos-minimal> Number of device nodes 0
nixos-minimal> Number of fifo nodes 0
nixos-minimal> Number of socket nodes 0
nixos-minimal> Number of directories 48714
nixos-minimal> Number of hard-links 0
nixos-minimal> Number of ids (unique uids + gids) 1
nixos-minimal> Number of uids 1
nixos-minimal>  root (0)
nixos-minimal> Number of gids 1
nixos-minimal>  root (0)
nixos-minimal> xorriso 1.5.6 : RockRidge filesystem manipulator, libburnia project.
nixos-minimal> 
nixos-minimal> xorriso : NOTE : Environment variable SOURCE_DATE_EPOCH encountered with value 315532800
nixos-minimal> Drive current: -outdev 'stdio:/nix/store/nk1kgxzgr1j9hlxxh3aikj3vl6ahfbn2-nixos-minimal-25.11.20260630.b6018f8-x86_64-linux.iso/iso/nixos-minimal-25.11.20260630.b6018f8-x86_64-linux.iso'
nixos-minimal> Media current: stdio file, overwriteable
nixos-minimal> Media status : is blank
nixos-minimal> Media summary: 0 sessions, 0 data blocks, 0 data, 67.1g free
nixos-minimal> xorriso : UPDATE :     194 files added in 1 seconds
nixos-minimal> Added 12 items from file 'pathlist'
nixos-minimal> xorriso : UPDATE :     194 files added in 1 seconds
nixos-minimal> xorriso : NOTE : Copying to System Area: 432 bytes from file '/nix/store/14z74x9xwwl08w77jdd24c4lhzkkk48q-syslinux-unstable-2019-02-07/share/syslinux/isohdpfx.bin'
nixos-minimal> libisofs: NOTE : Automatically adjusted MBR geometry to 1016/81/32
nixos-minimal> libisofs: NOTE : Aligned image size to cylinder size by 400 blocks
nixos-minimal> xorriso : UPDATE :  20.59% done
nixos-minimal> ISO image produced: 658368 sectors
nixos-minimal> Written to medium : 658368 sectors at LBA 0
nixos-minimal> Writing to 'stdio:/nix/store/nk1kgxzgr1j9hlxxh3aikj3vl6ahfbn2-nixos-minimal-25.11.20260630.b6018f8-x86_64-linux.iso/iso/nixos-minimal-25.11.20260630.b6018f8-x86_64-linux.iso' completed successfully.
nixos-minimal> 
```

### check-kernel-config — PASS

```text
Building the Faraday kernel configuration for faraday-prod (not the kernel)...
PASS: generated kernel configuration satisfies the network policy
```

### check-kernel-artifacts — PASS

```text
Module output: /nix/store/ag0zrq0w2hwpaki03gz8dxcymy7yx7c9-linux-6.12.93-modules
Policy symbols classified: 46
Module artifacts inspected: 6286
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
trace: Obsolete option `services.xserver.displayManager.autoLogin' is used. It was renamed to `services.displayManager.autoLogin'.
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
==========================
  STATIC: OK (42 checks)
```

## Still unproven by this file

Everything here is host-side and static. It says nothing about runtime
behaviour. The remaining gates are, in order:

1. Flash this exact ISO hash and run `verify-airgap` → `FARADAY: SEALED`.
2. Run `faraday-verify-media` → `FARADAY: MEDIA-OK`.
3. Run test B (USB immutability) — see tests/README.md.
4. Run test A (stateless reboot), including `FARADAY: TEARDOWN-COMPLETE`.
5. Record the results here and in SECURITY_AUDIT.md.
