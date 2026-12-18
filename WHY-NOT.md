# Why not use X instead?

An honest map of the field. None of these is wrong — they optimize for different things.

| Project | Pick it instead when… |
|---|---|
| [SeedSigner](https://github.com/SeedSigner/seedsigner) | you want a dedicated ~$50 device with no laptop involved at all |
| [Goldfish](https://github.com/getAlby/goldfish) | same, and you like its hand-filled card flow (those cards also load into Faraday Sparrow) |
| [airsign](https://github.com/patrickdugan/airsign) | you want verified boot (Secure Boot + dm-verity) *today*, taproot single-sig only, and don't need full Sparrow |
| [SignerOS](https://signeros.github.io/signeros/) | you want the smallest possible custom signer app (Buildroot + Qt) |
| [SafeKeepVault](https://github.com/Pasalon0404/SafeKeepVault) | you want Shamir splits and file-based transport instead of QR |
| [offline-wallet](https://github.com/olegfomenko/offline-wallet) | you trust a browser and want a single HTML file instead of an OS |
| [airgapped-nixos](https://github.com/vallops99/airgapped-nixos) | you want a NixOS config sketch to hack on (modules there are blacklisted, not compiled out) |
| [tails-sparrow](https://github.com/FelipeCOjeda/tails-sparrow) / Tails + Sparrow | you want Tor networking and persistence — the opposite trade-off |

## Why Faraday Sparrow exists

- **Full Sparrow as the signer** — the whole PSBT tooling on the trusted screen, not a minimal custom app.
- **Air gap at kernel level** — network drivers are *compiled out*, not blacklisted.
- **Bring your own coordinator** — any watch-only wallet that speaks PSBT-over-QR; BlueWallet is just one example.
- **SeedQR-native** — existing SeedSigner/Goldfish backup cards load straight in.
- **Reproducible and audited** — declarative Nix build, pinned inputs, audit in `SECURITY_AUDIT.md`.

Honest trade-off: full Sparrow has a larger attack surface than a minimal signer, and verified boot is not done yet (roadmap).
