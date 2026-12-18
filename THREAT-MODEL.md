# Threat model — Faraday Sparrow

The signer protects the seed of a wallet you spend from, using a watch-only coordinator (phone or desktop) that exchanges PSBTs with it over QR codes.

## Defends against

- **Remote exfiltration.** There is no network hardware path: WiFi, Bluetooth, Ethernet, USB network adapters, VM NICs, Thunderbolt and serial-modem IP are compiled out of the kernel, and no firmware is shipped. Nothing can phone home — including malware that rides in during a signing session.
- **Compromise of the online machine.** It never sees the seed, only public keys. It *can* lie about amounts — which is why the signer's screen is the trusted display and must be read before approving.
- **Persistence.** RAM-only: no swap, volatile logs, no storage writes. Power off = forget (the Goldfish/SeedSigner property).
- **Accidental network use.** No NetworkManager, no ssh, no DHCP client. `verify-airgap` re-checks any time.

## Does NOT defend against

- **Evil maid / a reflashed USB stick.** There is no verified boot yet (roadmap: Secure Boot + dm-verity). Keep the stick on your person, verify the ISO hash before flashing, prefer building from source.
- **BadUSB.** USB is open (cameras, hardware wallets). A malicious "camera" can inject keystrokes. Plug in only your own devices.
- **Compromised build inputs.** The build trusts the pinned `nixpkgs` and `btc-clients-nix` (which PGP-verifies Sparrow's release manifest). Review `flake.lock`, build yourself, compare ISO hashes.
- **Firmware or hardware implants** in the laptop, camera, or hardware wallet.
- **Shoulder-surfing the seed** as you type or scan it. A SeedQR card *is* the seed — treat it accordingly.

## Trust checklist

1. Build from source; commit `flake.lock`; record the ISO `sha256sum`.
2. Flash, then run `verify-airgap` on first boot — expect `FARADAY: SEALED`.
3. Read `SECURITY_AUDIT.md` (findings and fixes) and `WHY-NOT.md` (honest comparison).
