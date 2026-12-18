# Publishing Faraday Sparrow to Nostr (ngit)

Run these on **your own machine** — the Nostr keypair stays under your control.

## 0. Before publishing (in this repo)

```bash
nix flake lock                     # recommended: generate the lockfile first
git add flake.lock && git commit -m "Add flake.lock"
git log                            # check commit authorship; amend if you want your own name/email
```

## 1. Install ngit (installs both `ngit` and `git-remote-nostr`)

```bash
curl -fsSL https://ngit.dev/install.sh | bash
ngit --version && git-remote-nostr --version   # both must resolve
```

Alternatives: `nix profile add 'git+https://ngit.dev/ngit.git?ref=stable'` or `cargo install ngit`.

## 2. Create your identity (or bring one)

```bash
ngit account create --name "Faraday Sparrow"   # fresh keypair…
# …or: ngit account login                      # existing nostr key / NIP-46 remote signer
```

The secret goes into your OS credential store. **Back up the key it shows you — it is the repo's identity. Lose it and you can't push again.**

Privacy note: publishing this repo reveals that you run an air-gapped Bitcoin signer. A fresh pseudonymous key keeps that unlinked from your other Nostr identity.

## 3. Publish

From inside this repo:

```bash
ngit init --name "Faraday Sparrow" \
  --description "Full Sparrow on an amnesic USB. No radios in the kernel. Stateless NixOS Bitcoin signer — works with any watch-only wallet over QR (BlueWallet, Sparrow, Nunchuk…). SeedQR-native, reproducible build, security audit included." \
  --defaults
```

That publishes the repository announcement to Nostr, creates the repo on the default GRASP server, pushes your default branch, and configures the upstream. No signup needed. Then:

```bash
ngit repo        # shows what was published + the share URL
```

The repo appears on https://gitworkshop.dev/ and anyone can clone it:

```bash
git clone nostr://<your-npub>/faraday-sparrow
```

## 4. Afterwards

- Plain `git push` / `git pull`.
- Pull requests: a branch named `pr/…` becomes a PR on push (`ngit pr list`, `ngit pr view`, `ngit pr merge`). See https://ngit.dev/pull-requests
- Issues flow over Nostr too: https://ngit.dev/issues

## Suggested first issues to seed

1. **Verified boot (Secure Boot + dm-verity)** — the roadmap item (closes the gap with airsign).
2. **Drop `ignoreConfigErrors`** after a clean kernel build proves the structured config applies fully.
3. **Closure shrink** — drop the installer channel/stdenv from the ISO.
