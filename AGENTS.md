
---
## Project — Faraday Sparrow

Stateless, air-gapped Bitcoin signer: a NixOS live USB that boots any laptop
into full Sparrow with all network drivers compiled out of the kernel.
The seed lives in RAM only and is gone at power-off.

### Build & verify

- Build the ISO: `nix build .#nixosConfigurations.faraday.config.system.build.isoImage`
- Release gate (mandatory before trusting any image): boot it, run `verify-airgap`,
  expect `FARADAY: SEALED`. No exceptions, including for "small" changes.
- Any change to the kernel section of `configuration.nix`, or to flake inputs,
  requires a rebuild and a fresh release-gate run before merge.
- Keep `flake.lock` committed; inputs are pinned to commits in `flake.nix`.

### Docs to respect

- `SECURITY.md` — the storage claim, what the boot gates report, what has been
  checked, and what is out of scope. Extend it when changing security-relevant
  configuration.
- `PRODUCTION.md` — what the release profile changes, and the notes that keep it
  working.
- `TESTING.md` — host checks, QEMU, and the bench procedure with evidence rules.
- `README.md` — what the product is and how a user runs it.

### Safety rules for agents

- NEVER put seed words, SeedQR images, private keys (nsec/xprv), or real-wallet
  xpubs into commits, issues, PRs, comments, or logs.
- Preserve the air-gap invariants: no network daemons, no firmware, and no
  network kernel drivers may be added "for convenience" or "for testing".
- Assume the target machine is offline in all test instructions.


### Licence

The repository is Apache-2.0; the text is in `LICENSE`. Do not add code under an
incompatible licence, and do not edit `LICENSE`.

### Version bumps

`scripts/faraday-maintain` reports what is due; `--start` runs the gates for it.
Use `scripts/faraday-update` directly to move one input.
