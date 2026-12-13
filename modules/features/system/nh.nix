{
  flake.nixosModules.nh = { identity, ... }: {
    programs.nh = {
      enable = true;
      clean.enable = true;
      clean.extraArgs = "--keep-since 10d --keep 5 --optimise";
      flake = identity.dotfiles; # sets NH_OS_FLAKE variable for you
    };
  };
}
