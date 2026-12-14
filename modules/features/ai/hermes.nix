{ inputs, ... }: {
  flake.nixosModules.hermes =
    { pkgs, identity, ... }:
    {
      users.users.${identity.username}.linger = true;

      # binaire visible sur le PATH de l'agent et de l'utilisateur
      environment.systemPackages = [ pkgs.mcp-nixos ];

      # Secret déchiffré à l'activation système : côté home-manager il n'est
      # pas encore là quand l'activation de boot lit hermes-env.
      sops = {
        age.keyFile = "/home/phos/.config/sops/age/keys.txt";
        defaultSopsFile = ../../../secrets.yaml;
        secrets."hermes-env" = {
          owner = identity.username;
          mode = "0400";
        };
      };
    };

  flake.homeModules.hermes = {
    imports = [ inputs.hermes-agent.homeManagerModules.default ];

    programs.hermes-agent = {
      enable = true; # hermes CLI dans home.packages + HERMES_HOME exporté
      desktop.enable = true; # optionnel : app Desktop + entrée de menu
    };

    services.hermes-agent = {
      enable = true;
      gateway.enable = true;
      environmentFiles = [ "/run/secrets/hermes-env" ];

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
  };
}
