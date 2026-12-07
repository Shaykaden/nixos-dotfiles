# nix-index + comma : base préindexée et `, commande`.
{ inputs, ... }: {
  flake.homeModules.nix-index =
    { pkgs, ... }:
    let
      db = inputs.nix-index-database.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      imports = [ inputs.nix-index-database.homeModules.nix-index ];

      programs.nix-index.enable = true;
      programs.nix-index-database.comma.enable = true;

      # `nix-locate` lancé à la main garde la base full (tous les fichiers)
      programs.nix-index.package = db.nix-index-with-db;

      # le hook « command not found » ne cherche que des exécutables de /bin :
      # il source la base small (7 800 entrées, ~10 ms) au lieu de reparcourir
      # les 470 k entrées de la full (~1 s) à chaque commande inconnue
      programs.nix-index.enableZshIntegration = false;
      programs.nix-index.enableBashIntegration = false;
      programs.zsh.initContent = ''
        source ${db.nix-index-with-small-db}/etc/profile.d/command-not-found.sh
      '';
      programs.bash.initExtra = ''
        source ${db.nix-index-with-small-db}/etc/profile.d/command-not-found.sh
      '';
    };
}
