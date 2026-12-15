{
  self,
  inputs,
  ...
}:
{
  flake.nixosConfigurations.kongou = inputs.nixpkgs.lib.nixosSystem {
    specialArgs.identity = import ./_identity.nix;

    modules = [
      self.nixosModules.kongouConfiguration
      inputs.sops-nix.nixosModules.sops
      inputs.quadlet-nix.nixosModules.default
    ];
  };
}
