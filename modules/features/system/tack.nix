{
  flake.nixosModules.tack = {
    programs.tack = {
      enable = true;
      nixConfTokens = true;
    };
  };
}
