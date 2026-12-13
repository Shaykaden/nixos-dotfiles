{ inputs, ... }: {
  flake.nixosModules.hermes =
    { pkgs, identity, ... }:
    {
      users.users.${identity.username}.linger = true;

      # binaire visible sur le PATH de l'agent et de l'utilisateur
      environment.systemPackages = [ pkgs.mcp-nixos ];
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

      # serveur MCP mcp-nixos (paquet fourni par flake.nixosModules.hermes) ;
      # chemin littéral : le PATH du process de l'agent ne contient pas /run/current-system/sw/bin
      mcpServers.nixos.command = "/run/current-system/sw/bin/mcp-nixos";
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
