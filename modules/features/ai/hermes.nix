{ inputs, ... }: {
  flake.nixosModules.hermes = {
    users.users.phos.linger = true;
  };

  flake.homeModules.hermes = { config, ... }: {
    imports = [
      inputs.hermes-agent.homeManagerModules.default
      inputs.sops-nix.homeManagerModules.sops
    ];

    programs.hermes-agent = {
      enable = true; # hermes CLI dans home.packages + HERMES_HOME exporté
      desktop.enable = true; # optionnel : app Desktop + entrée de menu
    };

    services.hermes-agent = {
      enable = true;
      gateway.enable = true;
      environmentFiles = [ config.sops.secrets."hermes-env".path ];

      settings = {
        model = {
          default = "deepseek-chat";
          base_url = "https://api.deepseek.com";
        };
      };
    };

    sops = {
      age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
      defaultSopsFile = ../../../secrets.yaml; # racine du dépôt
      secrets."hermes-env" = {
        format = "yaml";
      };
    };
  };
}
