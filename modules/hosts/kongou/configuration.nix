# Configuration de l'hôte kongou : NAS qui héberge les services.
# Le reste vient du profil nas (modules/profiles/nas.nix).
{ self, inputs, ... }: {
  flake.nixosModules.kongouConfiguration =
    { identity, ... }:
    {
      imports = [
        inputs.home-manager.nixosModules.home-manager
        self.nixosModules.kongouHardware # hardware-configuration.nix (généré)
        self.nixosModules.nas # profil machine : socle + services tailscale
        self.nixosModules.disks-mergefs # disques UNRAID : XFS individuel + pool mergerfs
        ./_hardware.nix # spécificités matérielles de cet hôte
      ];

      networking.hostName = identity.hostName;

      # Comptes de la machine ; la config home de chacun est branchée juste en dessous.
      users.users.${identity.username} = {
        isNormalUser = true;
        description = "Kongou";
        extraGroups = [ "wheel" ];
      };

      #==== home-manager configuration
      home-manager.extraSpecialArgs = { inherit identity; };
      home-manager.users.${identity.username} = self.homeModules.kongouConfiguration;

      system.stateVersion = "26.11"; # release d'installation, ne pas modifier
    };

  flake.homeModules.kongouConfiguration = { identity, ... }: {
    imports = [ self.homeModules.nas ];

    home = {
      username = identity.username;
      homeDirectory = identity.home;
    };

    nixpkgs.config.allowUnfree = true;
    programs.bash.enable = true;
    programs.bash.shellAliases.ll = "ls -l";

    home.stateVersion = "26.11";
  };
}
