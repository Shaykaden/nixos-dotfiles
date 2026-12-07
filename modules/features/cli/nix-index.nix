# nix-index + comma : base préindexée et `, commande`.
{ inputs, ... }: {
  flake.homeModules.nix-index = {
    imports = [ inputs.nix-index-database.homeModules.nix-index ];

    programs.nix-index.enable = true;
    programs.nix-index-database.comma.enable = true;
  };
}
