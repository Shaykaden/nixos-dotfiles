{ self, inputs, ... }: {
  flake.nixosConfigurations.gem = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit self; };
    modules = [ ./_configuration.nix ];
  };
}
