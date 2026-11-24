{
  flake.nixosModules.storage = {
    services.udisks2.enable = true;
  };

  flake.homeModules.storage = { pkgs, ... }: {
    services.udiskie = {
      enable = true;
      settings = {
        # workaround for
        # https://github.com/nix-community/home-manager/issues/632
        program_options = {
          # replace with your favorite file manager
          file_manager = "${pkgs.nautilus}/bin/nemo";
        };
      };
    };
  };
}
