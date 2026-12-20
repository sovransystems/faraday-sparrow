{
  description = "Faraday Sparrow — full Sparrow on an amnesic USB. No radios in the kernel.";

  inputs = {
    # Pinned to commit (SECURITY.md F5) — nixpkgs release-26.11 rev
    # 278fc098, whose version string is 26.11.3145.278fc09. That string is
    # the same one embedded in the ISO filename; it is a nixpkgs version, not a
    # date, so it will not move when the pin does.
    # To update: pick the new branch commit deliberately, rebuild, re-verify.
    nixpkgs.url = "github:NixOS/nixpkgs/278fc0985ac9e8660f513971a9192699f0b63dd1";

    # Sparrow from emmanuelrosa/btc-clients-nix — also pinned.
    btc-clients-nix = {
      url = "github:emmanuelrosa/btc-clients-nix/42e933f66fba57c1285d029a469c6e204d7321ff";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # NOTE: the whole inputs set must be captured as `inputs` (it is passed to
  # specialArgs for configuration.nix). The previous destructuring pattern left
  # `inputs` undefined and the flake would not evaluate (audit F1, fourth bug).
  outputs = { self, nixpkgs, btc-clients-nix, ... }@inputs: {
    nixosConfigurations.faraday = nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs; };
      modules = [
        { nixpkgs.hostPlatform = "x86_64-linux"; }
        ./configuration.nix
      ];
    };

    # Production profile: same kernel policy and release gate, no terminal, no
    # sudo, no package manager, RAM-only session state, read-only boot media and
    # an explicit teardown. See PRODUCTION.md.
    nixosConfigurations.faraday-prod = nixpkgs.lib.nixosSystem {
      specialArgs = { inherit inputs; };
      modules = [
        { nixpkgs.hostPlatform = "x86_64-linux"; }
        ./configuration.nix
        ./profiles/production.nix
      ];
    };
  };
}
