{
  description = "Faraday Sparrow — full Sparrow on an amnesic USB. No radios in the kernel.";

  inputs = {
    # Pinned to commit (SECURITY_AUDIT.md F5) — nixpkgs release-25.11 rev
    # b6018f87, whose version string is 25.11.20260630.b6018f8. That string is
    # the same one embedded in the ISO filename; it is a nixpkgs version, not a
    # date, so it will not move when the pin does.
    # To update: pick the new branch commit deliberately, rebuild, re-verify.
    nixpkgs.url = "github:NixOS/nixpkgs/b6018f87da91d19d0ab4cf979885689b469cdd41";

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
      system = "x86_64-linux";
      specialArgs = { inherit inputs; };
      modules = [ ./configuration.nix ];
    };

    # Production profile: same kernel policy and release gate, no terminal, no
    # sudo, no package manager, RAM-only session state, read-only boot media and
    # an explicit teardown. See docs/PRODUCTION-HARDENING.md.
    nixosConfigurations.faraday-prod = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = { inherit inputs; };
      modules = [
        ./configuration.nix
        ./profiles/production.nix
      ];
    };
  };
}
