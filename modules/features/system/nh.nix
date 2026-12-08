{
  flake.nixosModules.nh = {
    programs.nh = {
      enable = true;
      clean.enable = true;
      clean.extraArgs = "--keep-since 10d --keep 5 --optimise";
      flake = "/home/phos/dotfiles"; # sets NH_OS_FLAKE variable for you
      # TODO : add variable for username
    };
  };
}
