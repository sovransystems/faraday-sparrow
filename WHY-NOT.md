# Alternatives and trade-offs

Faraday Sparrow is one point in a broad design space. Dedicated signing devices, minimal signer applications, general live operating systems, and full Sparrow sessions optimize for different threats and workflows.

The third-party comparisons below are orientation, not security endorsements. Features and maintenance status can change; consult current upstream documentation and evaluate each project independently.

| Project | Consider it when |
|---|---|
| [SeedSigner](https://github.com/SeedSigner/seedsigner) | You want a dedicated, low-cost signing device rather than a general-purpose laptop |
| [Goldfish](https://github.com/getAlby/goldfish) | You want a dedicated-device workflow and its card-based approach |
| [airsign](https://github.com/patrickdugan/airsign) | Its verified-boot approach and narrower signing scope better match your requirements |
| [SignerOS](https://signeros.github.io/signeros/) | You prefer a smaller purpose-built signer application and Buildroot-based system |
| [SafeKeepVault](https://github.com/Pasalon0404/SafeKeepVault) | You need Shamir-based workflows or file-based transport rather than the workflow described here |
| [offline-wallet](https://github.com/olegfomenko/offline-wallet) | A browser-based, single-file tool better matches your operational model |
| [airgapped-nixos](https://github.com/vallops99/airgapped-nixos) | You want a different NixOS starting point and are comfortable evaluating its enforcement model |
| [tails-sparrow](https://github.com/FelipeCOjeda/tails-sparrow) or Tails with Sparrow | You want a general amnesic desktop, networking, or optional persistence rather than a signing-focused image |

## Why Faraday Sparrow exists

### Full Sparrow on the signing display

The project retains Sparrow transaction-review and PSBT tooling rather than implementing a separate minimal wallet interface. This improves familiarity and capability at the cost of a larger application and graphical-stack attack surface.

### Kernel policy instead of blacklists alone

The defined network paths are disabled in the kernel configuration. Module blacklists remain defense-in-depth rather than the primary enforcement mechanism.

The policy is extensive and testable, but it is not a proof against privileged modification, replacement modules, malicious firmware, or every possible exfiltration channel.

### Coordinator independence

The primary interface is PSBT-over-QR. A compatible watch-only coordinator constructs and broadcasts transactions while the signer reviews and signs them locally.

QR transport avoids a network cable but does not make untrusted QR or PSBT input inherently safe.

### Declarative builds and explicit verification

Nix defines the image, lock files pin its inputs, and tracked checks cover the kernel policy and mapped module artifacts.

These are useful engineering controls. They do not establish universal bit-for-bit reproducibility, trustworthy upstream inputs, or an independent audit.

## Principal trade-offs

- A laptop offers a large screen and familiar hardware but has substantially more firmware and hardware complexity than a small dedicated signer.
- Full Sparrow offers capable transaction tooling but increases application and display-stack attack surface.
- A RAM-backed session reduces routine persistence but does not prevent storage writes or guarantee forensic erasure.
- USB camera and wallet support enables useful workflows but preserves BadUSB and device-permission risks.
- The current image lacks verified boot and retains development-oriented local access.
- QR workflows can be cumbersome for large or complex transactions and require compatible coordinator support.

Choose Faraday Sparrow only if its workflow and documented residual risks fit your threat model. A dedicated signing device or a system with an implemented and validated boot-integrity design may be a better choice for other users.
