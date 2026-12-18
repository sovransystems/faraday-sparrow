# Security Audit — Faraday Sparrow (Sparrow Signer USB)

**Date:** 2026-12-17 · **Scope:** `flake.nix`, `configuration.nix`, and the claims made in `README.md`
**Method:** static review; every priority/merge claim verified against nixos-25.11 module sources. Nix is not available in this environment, so no build was executed — the first remediation step is `nix flake check`.

## Remediation log (applied 2026-12-17)

| ID | Status | What was done |
|----|--------|---------------|
| F1 | **Fixed** | `mkForce` on contested options; deleted `services.networkmanager.enable` and `isoImage.includeSystemClosureForVerification`; **plus a 4th eval bug found while fixing: `flake.nix` referenced an undefined `inputs` in `outputs` — now captured with `@inputs`** |
| F2 | **Fixed** | `hardware.enableAllHardware = lib.mkForce false`, `hardware.firmware = lib.mkForce [ ]`, initrd list stands alone |
| F3 | **Fixed** | Kernel adds: `CFG80211, MAC80211, VIRTIO_NET, VMXNET3, VSOCKETS, THUNDERBOLT, USB4, PPP, SLIP, AX25, IEEE802154, NFC, MHI_BUS = no`. `USB_SERIAL`/`USB_ACM` deliberately kept (Jade/HWI), with PPP/SLIP gone there is no IP path |
| F4 | **Partially fixed** | `ignoreConfigErrors` kept deliberately (first-build safety) but release gate is now mandatory in README; `CFG80211/MAC80211` set explicitly to enable dropping the flag after a clean build |
| F5 | **Fixed** | Both inputs pinned to commits (nixpkgs `b6018f87…`, btc-clients-nix `42e933f6…`); README instructs committing `flake.lock` + recording ISO sha256 |
| F6 | **Fixed** | root locked (`initialHashedPassword = mkForce "!"`), `wheelNeedsPassword = mkForce true`, extraGroups forced clean |
| F7 | **Fixed** | docs `mkForce false` |
| F8 | Accepted | Physical custody + ISO sha256 discipline documented; Secure Boot out of scope |
| F9 | **Partially fixed** | `hardware.ledger.enable = true`, `hidraw`/`usb` uaccess udev rules added; BadUSB risk remains inherent (documented) |
| F10 | Accepted | X11 retained (Sparrow stack); noted |
| F11 | **Fixed** | sysctls added |
| F12 | **Partially fixed** | git disabled, memtest86 dropped; channel/rsync/stdenv trim left optional |
| F13 | Documented | README note: rebuild + re-verify cadence |
| F14 | **Fixed** | i3 kiosk config rewritten against the real NixOS i3 module API (`configFile` + generated i3 config); the earlier `window.rules` / attrs `config` / `extraConfig` forms were phantom options (Home Manager's API, not NixOS) |

**2026-12-17, first build:** eval surfaced three further phantom options (`isoImage.supportedFileSystems`, `windowManager.i3.config`, `windowManager.i3.extraConfig`). Removed/replaced after verifying the complete option surface against the pinned nixpkgs commit (iso-image.nix, i3.nix, both display-manager module trees, accountsservice, ledger, memtest).

**2026-12-17, first build #2:** kernel config merge — `common-config.nix` defines `AX25 = module`, `HAMRADIO = yes`, `WAN = yes` at the same priority as `structuredExtraConfig`; equal-priority conflicts abort the build. Every `structuredExtraConfig` value is now `lib.mkForce`d (policy wins), and `HAMRADIO`/`WAN` — which common-config silently turns ON — joined the kill-list.

**2026-12-17, first build #3:** `services.accounts-daemon.enable` — `lightdm.nix` sets it `true` unconditionally (set-session + `wants=`). Dropped our `false` rather than forcing: AccountsService is display-manager plumbing (local session metadata), not network surface.

**Still open:** run `nix flake check` / first build on a Linux x86_64 host — static analysis cannot replace one successful evaluation; then execute the README release gate on the booted stick.

## Verdict

The design is sound (stateless, no network hardware, camera-only QR path), but **the configuration as written does not evaluate** (two hard module conflicts and one invalid option), and several README claims (no firmware, docs off, initrd minimal) **do not survive module merging**. None of this is unfixable — most fixes are one-liners — but do not flash a stick until F1–F5 are fixed and verified.

## Findings

| ID | Severity | Finding |
|----|----------|---------|
| F1 | **Critical** | Config fails to evaluate: 2 conflicting definitions + 1 invalid option |
| F2 | **High** | `hardware.enableAllHardware = true` (from the installer) defeats the no-firmware claim and loads extra kernel drivers |
| F3 | **High** | Network kill-list misses `VIRTIO_NET`, Thunderbolt, PPP/SLIP, IEEE 802.15.4, NFC, PCIe WWAN |
| F4 | **High** | `ignoreConfigErrors = true` can silently drop the air-gap disables |
| F5 | **High** | Supply chain unpinned: no `flake.lock`, floating `btc-clients-nix` and `nixos-25.11` |
| F6 | **Medium** | Root has an empty password and sudo is passwordless (installer defaults) |
| F7 | **Medium** | "Docs disabled" claim false — `mkImageMediaOverride` forces them on |
| F8 | **Medium** | No boot integrity: the USB stick can be silently reflashed (evil maid) |
| F9 | **Medium** | USB trust model: BadUSB keystroke injection; hardware-wallet udev rules missing |
| F10 | Low | X11 keylogging surface for any local client |
| F11 | Low | No kernel hardening sysctls |
| F12 | Low | Closure contains git, rsync, a nixpkgs channel, stdenv — "only Sparrow" is inaccurate |
| F13 | Low | Kernel pin (`linux_6_12`) and branch pin will age; no update process |
| F14 | Low | Unverified option syntax in `configuration.nix` (i3 `window.rules`) |

## F1 — Critical: the flake does not evaluate (verified against sources)

Three independent breakages in `configuration.nix`:

1. **`networking.networkmanager.enable`** — `installation-device.nix` sets it `true` plainly; we set `false` plainly. Two plain definitions of a boolean that differ → "conflicting definition values" eval error.
2. **`hardware.enableRedistributableFirmware`** — `all-hardware.nix` sets it `true` plainly (because `installation-cd-base.nix` sets `hardware.enableAllHardware = true` plainly, and we never disable it); we set `false` plainly → same eval error.
3. **`services.networkmanager.enable`** — this option does not exist (the real one is `networking.networkmanager.*`), and **`isoImage.includeSystemClosureForVerification`** does not exist (the real one is `isoImage.includeSystemBuildDependencies` [2](https://github.com/NixOS/nixpkgs/blob/master/nixos/modules/installer/cd-dvd/iso-image.nix)) → "option does not exist" eval errors.

**Fix:**

```nix
hardware.enableAllHardware = lib.mkForce false;          # kills the source of F2 too
networking.networkmanager.enable = lib.mkForce false;
# delete: services.networkmanager.enable
# delete: isoImage.includeSystemClosureForVerification
```

## F2 — High: `hardware.enableAllHardware = true` breaks two claims

Even after the F1 conflicts are resolved the wrong way (e.g. only mkForcing `enableRedistributableFirmware`), keeping `enableAllHardware = true` means:

- **"No firmware" is false:** `hardware.firmware` is a **list option and lists merge by concatenation** — our `hardware.firmware = [ ]` contributes nothing and cannot clear firmware another module adds. Only `lib.mkForce [ ]` or removing the source (`enableAllHardware = false`) works.
- **Initrd bloat + drivers:** `all-hardware.nix` concatenates many modules into `boot.initrd.availableKernelModules`, including `virtio_net`, `vmxnet3`, `vsock`, and FireWire (`ohci1394`, `sbp2`). Note **`VIRTIO_NET` does not depend on `ETHERNET`** in Kconfig — our `ETHERNET = no` does not kill it.

**Fix:** `hardware.enableAllHardware = lib.mkForce false;` (as in F1) plus, defensively, `hardware.firmware = lib.mkForce [ ];`.

## F3 — High: incomplete network kill-list

`WLAN/WIRELESS/BT/ETHERNET/USB_NET = no` is good but does not cover every path to a network interface:

| Missed option | Threat |
|---|---|
| `VIRTIO_NET` (survives `ETHERNET=n`), `VMXNET3`, `VSOCKETS` | network inside VMs (QEMU/VirtualBox/VMware) |
| `THUNDERBOLT`, `USB4` (incl. `THUNDERBOLT_NET`) | Thunderbolt networking; also DMA |
| `PPP`, `SLIP` | IP over USB-serial LTE/hotspot modems |
| `IEEE802154`, `NFC` | USB radio dongles (802.15.4/6LoWPAN), NFC |
| `MHI_BUS` / MHI WWAN | PCIe LTE modems (Fibocom/Quectel) |

Mitigating: no firmware (F2) stops most of these in practice, and there is no network userspace. Still, add `= no` for each line above — it is free. Verify with `zgrep` afterwards (README already has the commands).

## F4 — High: `ignoreConfigErrors = true` can silently defeat the whole design

The air-gap claim rests on `structuredExtraConfig` values that this flag allows the build to ignore when they conflict (e.g. `WIRELESS = no` vs dependents like `CFG80211`). A silent partial application is the worst failure mode for this project.

**Fix:** (a) keep the flag only for the first build; (b) treat runtime verification as a **release gate, not a suggestion** — boot the stick and confirm before first use:

```bash
zgrep -E 'CONFIG_(WLAN|WIRELESS|BT|ETHERNET|USB_NET|VIRTIO_NET|THUNDERBOLT|PPP|SLIP|IEEE802154|NFC|MHI)' /proc/config.gz
ip link          # only `lo`
lsmod            # no network modules
```

(c) better: explicitly set the dependents too (`CFG80211 = no; MAC80211 = no; …`) and drop `ignoreConfigErrors` entirely.

## F5 — High: supply chain is unpinned

`flake.nix` floats: `btc-clients-nix` has no ref, `nixpkgs` tracks the moving `nixos-25.11` branch, and **no `flake.lock` is committed** — the first `nix build` resolves whatever upstream is *that day*. A compromised `emmanuelrosa/btc-clients-nix` (or branch rewrite) would change what you boot as your signer.

Positive: btc-clients-nix downloads Sparrow from official releases and **PGP-verifies the manifest** against a bundled `publickey.asc` — but that key is bundled by the same repo, so it only helps if the repo commit is pinned.

**Fix:** pin both inputs to commit SHAs, run `nix flake lock`, review and commit `flake.lock`, and record `sha256` of the built ISO.

## F6 — Medium: empty root password + passwordless sudo

Verified in `installation-device.nix`: `users.users.root.initialHashedPassword = ""`, `users.users.nixos.initialHashedPassword = ""`, and `security.sudo.wheelNeedsPassword = mkImageMediaOverride false`. Physical keyboard access = root. Inherent to a kiosk, but the empty root password is avoidable:

```nix
users.users.root.initialHashedPassword = lib.mkForce "!";   # lock root
security.sudo.wheelNeedsPassword = lib.mkForce true;        # mkForce(50) beats mkImageMediaOverride(60)
```

## F7 — Medium: docs are NOT disabled

`installation-device.nix` sets `documentation.enable` and `documentation.nixos.enable` with `mkImageMediaOverride` (priority 60), which beats our plain `false` (priority 100) but **yields to `lib.mkForce`** (50) [1](https://nixos-and-flakes.thiscute.world/nixos-with-flakes/modularize-the-configuration). Same for the sudo setting in F6. Fix: `lib.mkForce false` on both doc options.

## F8 — Medium: no boot/OS integrity

No Secure Boot or measured boot; anyone with minutes of access to the stick can reflash it with a modified signer that, e.g., shows correct addresses but leaks the seed via the screen/QR. Residual, but a signer makes it high-impact. Mitigations: physical custody (keep it on you), build from source yourself (this design does), record and compare the ISO `sha256` before each use, tamper-evident storage. For high-value keys consider a full-disk install with Secure Boot (lanzaboote) instead of a live USB.

## F9 — Medium: USB trust model + hardware-wallet gap

- **BadUSB:** USB is fully enabled (by requirement). A malicious "camera"/charger can emulate a keyboard and inject commands (e.g. `Super+t` + shell commands) as the seat user. Accept with discipline: plug in only your own devices; consider physical port covers.
- **Hardware wallets may not work:** no udev rules for Ledger/Trezor — HID device nodes default to root-only. Add `hardware.ledger.enable = true;` and vendor udev rules for Trezor (verify device IDs before use).

## F10–F14 — Low

- **X11:** any X client in the session can keylog. Minimal here; Wayland is the long-term fix.
- **Sysctl hardening** (add):

```nix
boot.kernel.sysctl = {
  "kernel.kptr_restrict" = 2;
  "kernel.dmesg_restrict" = 1;
  "kernel.unprivileged_bpf_disabled" = 1;
  "kernel.yama.ptrace_scope" = 1;
  "perf_event_paranoid" = 3;
};
```

- **Closure:** the installer profile ships `git` (mkDefault — disable it), `rsync`, full `stdenvNoCC`, a nixpkgs channel (`channel.nix`), busybox, jq. Harmless without network, but contradicts "only Sparrow" and inflates the ISO. Consider `programs.git.enable = lib.mkForce false;` and dropping installer conveniences (`channel.nix`, `clone-config.nix`) from the import chain if size/surface matters.
- **Aging pins:** rebuild on new `linux_6_12` point releases / nixos-25.11 updates; re-run the F4 verification each time.
- **Syntax:** i3 `window.rules` is likely `window.commands` in the NixOS i3 module — verify at first eval (UX, not security).

## Positive findings

- **sshd is off** — `installation-device.nix` sets `services.openssh.enable = mkDefault true`; our plain `false` wins. ✅
- Volatile journal (`Storage=volatile`), no swap (both definitions empty), tmpfs `/tmp`; the live root itself is RAM-backed. ✅
- Camera udev rule is `0660` scoped to group `video` — not world-readable. ✅
- Module blacklists as defense-in-depth; `inputs.nixpkgs.follows = "nixpkgs"` avoids a second nixpkgs. ✅
- README already contains runtime verification commands — promote them to a release gate (F4).

## Recommended order

1. F1 + F2 + F7 + F6 (one edit; makes the build correct and the claims true)
2. F3 (kernel additions) and F4 (drop `ignoreConfigErrors`, verify)
3. F5 (pin + lock + record ISO hash)
4. F9 (udev rules), then F11 (sysctls), F12 (closure trim) as desired
