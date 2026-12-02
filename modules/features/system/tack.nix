{ inputs, lib, ... }: {
  flake.nixosModules.tack = {
    programs.tack = {
      enable = true;
      nixConfTokens = true;
    };
  };

  flake.homeModules.tack = { config, ... }: {
    imports = [ inputs.sops-nix.homeManagerModules.sops ];

    # Défauts pour rester utilisable hors du profil workstation (hermes les
    # redéfinit sans mkDefault) ; valeur attendue dans secrets.yaml :
    # `github-token: github_pat_…` (PAT nu, pas `GITHUB_TOKEN=…`).
    sops.age.keyFile = lib.mkDefault "${config.home.homeDirectory}/.config/sops/age/keys.txt";
    sops.defaultSopsFile = lib.mkDefault ../../../secrets.yaml;

    sops.secrets."github-token" = { };

    # Lu par tack quand TACK_NIX_CONF_TOKENS est actif, et par nix.
    sops.templates."nix-conf" = {
      content = "access-tokens = github.com=${config.sops.placeholder."github-token"}\n";
      path = "${config.xdg.configHome}/nix/nix.conf";
    };
  };
}
