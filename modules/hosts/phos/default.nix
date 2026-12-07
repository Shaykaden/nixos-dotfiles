{
  self,
  inputs,
  ...
}:
{
  flake.nixosConfigurations.phos = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      self.nixosModules.phosConfiguration
      inputs.chaotic.nixosModules.default
      inputs.nix-flatpak.nixosModules.nix-flatpak
      inputs.sops-nix.nixosModules.sops
      inputs.nixarr.nixosModules.default
      inputs.quadlet-nix.nixosModules.default
    ];
  };
}
