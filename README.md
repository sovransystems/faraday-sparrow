# Faraday Sparrow

**Full Sparrow on an amnesic USB. No radios in the kernel.**

Boot any laptop from this stick and it becomes a stateless Bitcoin signer — like a Goldfish/SeedSigner, but the laptop is the device and Sparrow is the brain. The seed lives only in RAM; power off and it's gone.

```
 any watch-only wallet  --QR-->  signer camera   unsigned PSBT
 any watch-only wallet  <--QR--  signer screen   signed PSBT
```

No cable, no network, ever. Only public keys cross to the watch-only side.

**Works with any watch-only wallet that speaks PSBT-over-QR** — Sparrow desktop, BlueWallet, Nunchuk, Electrum, Specter… The signer side is plain Sparrow (UR / BBQr / base64 QRs).

## Build & flash (Linux x86_64 + Nix)

```bash
cd faraday-sparrow
git init && git add .
nix build .#nixosConfigurations.faraday.config.system.build.isoImage
sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync   # your USB — careful
```

First build compiles the kernel (~10-20 min); after that it's cached. Inputs are pinned in `flake.nix` — commit the generated `flake.lock`, and record `sha256sum` of the ISO.

## Use

### 1. Load the seed — signer only

Boot the USB → Sparrow opens fullscreen. Create or load the seed here, never anywhere else: **scan a SeedQR** (Goldfish/SeedSigner cards work — Standard and Compact), generate a new seed, or type the words.

### 2. Pair your watch-only wallet — once, public keys only

On the signer: **File > Export Wallet > Output Descriptor** → show as QR. On the watch-only side, import it (scan or paste). Done — it can watch and build, never spend.

*Example, BlueWallet:* **+** → **Import wallet** → **Scan**; then ⋯ → Settings → **Hardware Wallet** on (enables PSBTs). *Example, Sparrow desktop:* New Wallet → **Airgapped Hardware Wallet** → SeedSigner → Scan.

### 3. Sign

1. Watch-only wallet: build the payment → show the **PSBT QR**.
2. Signer: **File > Open Transaction > From QR**. **Check amount, fee and addresses on the signer's screen — it is the trusted display.** Sign.
3. Signer shows the signed QR → the watch-only wallet scans it back → broadcast.

### 4. Unplug

Power off. Seed and session vanish.

## Release gate — verify before first use (mandatory)

The kernel build still carries `ignoreConfigErrors`, so prove the air gap on the booted stick:

```bash
verify-airgap     # prints FARADAY: SEALED or the failures
```

It checks: no interfaces but `lo`, no network modules, all network `CONFIG_*` unset, no NetworkManager/ssh, camera + hardware-wallet nodes. See `THREAT-MODEL.md` for what this does *not* prove.

## Notes

- Keys: `Super+t` terminal, `Super+f` fullscreen, `Super+q` close, `Super+Shift+e` exit.
- SeedQR loading is native to Sparrow (Standard + Compact) — Goldfish's hand-filled cards scan in too.
- Cameras: USB webcams and most laptop cameras work as-is; some newer Intel laptop cameras need firmware (see `configuration.nix`).
- Hardware wallets work over USB (udev rules included). Verify: `ls -l /dev/hidraw*`.
- User `nixos` / password `nixos`; root locked; sudo asks for the password.
- Network is compiled out of the kernel — WiFi, BT, Ethernet, USB adapters, VM NICs, Thunderbolt, serial modems. No firmware at all.
- Read the signer screen, not the watch-only screen, before approving. The online side can lie.
- Rebuild on new kernel point releases and re-run the release gate.

## Project

- `THREAT-MODEL.md` — what it defends, what it doesn't
- `WHY-NOT.md` — related projects and when to use those instead
- `SECURITY_AUDIT.md` — the audit (14 findings, fixes applied)
- Roadmap: verified boot (Secure Boot + dm-verity), closure shrink
