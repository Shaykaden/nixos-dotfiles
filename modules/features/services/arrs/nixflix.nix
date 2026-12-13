{ inputs, ... }: {
  flake.nixosModules.nixflix = { config, identity, ... }: {
    imports = [ inputs.nixflix.nixosModules.default ];

    nixflix = {
      enable = true;
      mediaDir = "/data/arrs/media";
      downloadsDir = "/data/arrs/torrent";

      # serviceDependencies = [ "tailscale.service" ]; # A voir quand je pourrais l'ajouter

      radarr = {
        enable = true;
        # mediaDirs (useful ?)
        config = {
          apiKey._secret = config.sops.secrets."radarr-apikey".path;
          hostConfig = {
            applicationUrl = "https://radarr.${identity.domain}";
            authenticationMethod = "oidc";
            authenticationRequired = "enabled";
            username = null;
            password = null;
            # source des requêtes = Traefik, sur la loopback
            trustedNetworks = "127.0.0.1/32";

            oidc = {
              authority = "https://tinyauth.${identity.domain}";
              clientId = "radarr";
              clientSecret._secret = config.sops.secrets."arrs-oidc-secret".path;
              userIdentifier = identity.email;
            };
          };
        };
      };

      sonarr = {
        enable = true;
        config = {
          apiKey._secret = config.sops.secrets."sonarr-apikey".path;
          hostConfig = {
            applicationUrl = "https://sonarr.${identity.domain}";
            authenticationMethod = "oidc";
            authenticationRequired = "enabled";
            username = null;
            password = null;
            trustedNetworks = "127.0.0.1/32";

            oidc = {
              authority = "https://tinyauth.${identity.domain}";
              clientId = "sonarr";
              # même secret que Radarr : un client tinyauth par arr, une seule valeur
              clientSecret._secret = config.sops.secrets."arrs-oidc-secret".path;
              userIdentifier = identity.email;
            };
          };
        };
      };
    };

    sops.secrets."radarr-apikey" = { };
    sops.secrets."sonarr-apikey" = { };
    sops.secrets."arrs-oidc-secret" = { };
  };
}
