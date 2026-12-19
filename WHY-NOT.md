# Alternatives and trade-offs

Faraday Sparrow is designed for a specific workflow: **stateless Sparrow signing sessions on an ordinary laptop, using a live USB, your own seed backup, and QR-based PSBT transport.**

It is a strong fit when you want:

- No dedicated signing hardware
- Upstream Sparrow rather than a bespoke wallet application
- No persistent secret or wallet state required on the signer
- A watch-only coordinator that retains public wallet state
- Network paths disabled in kernel configuration rather than only blacklisted
- A declarative, pinned build with explicit policy and artifact checks

A dedicated signing device or another live OS may be a better fit when hardware minimization, boot integrity, networking, persistence, or a smaller application is the priority.

## Alternatives

Third-party features and maintenance status change. These comparisons are orientation, not security endorsements; evaluate current upstream documentation.

| Project | Consider it when |
|---|---|
| [SeedSigner](https://github.com/SeedSigner/seedsigner) | You want a dedicated, low-cost signing device |
| [Goldfish](https://github.com/getAlby/goldfish) | You prefer a dedicated-device and card-based workflow |
| [airsign](https://github.com/patrickdugan/airsign) | Its boot-integrity approach and application scope better match your needs |
| [SignerOS](https://signeros.github.io/signeros/) | You prefer a smaller purpose-built signer and Buildroot-based system |
| [SafeKeepVault](https://github.com/Pasalon0404/SafeKeepVault) | You need Shamir-based or file-transport workflows |
| [offline-wallet](https://github.com/olegfomenko/offline-wallet) | A browser-based, single-file tool fits your operational model |
| [airgapped-nixos](https://github.com/vallops99/airgapped-nixos) | You want a different NixOS starting point and enforcement model |
| [tails-sparrow](https://github.com/FelipeCOjeda/tails-sparrow) or Tails with Sparrow | You want networking, a general amnesic desktop, or optional persistence |

## Trade-offs

- **Ordinary laptop versus dedicated device:** a laptop provides a large display and familiar hardware, but has more hardware and firmware complexity.
- **Stateless sessions versus persistent signer storage:** no signer wallet state needs to be preserved, but the wallet must be restored for each session. Complex wallets may require policy information in addition to a SeedQR.
- **Full Sparrow versus a minimal signer:** Sparrow provides capable tooling at the cost of a larger application and graphical stack.
- **QR versus wired transport:** QR avoids a data cable but requires compatible coordinators and can be cumbersome for large transactions.
- **Current image versus a hardened appliance:** development access remains, and verified boot is not yet implemented.

## Bottom line

Choose Faraday Sparrow for **fresh Sparrow signing sessions using hardware you already have, without requiring persistent wallet state on the signer**.

Choose another tool when its hardware model, application scope, transport, persistence model, or boot-integrity design better fits your requirements.
