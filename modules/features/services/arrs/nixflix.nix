{ inputs, ... }: {
  flake.nixosModules.nixflix = { config, ... }: {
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
            applicationUrl = "https://radarr.boshi.moe";
            authenticationMethod = "oidc";
            authenticationRequired = "enabled";
            username = null;
            password = null;
            # source des requêtes = Traefik, sur la loopback
            trustedNetworks = "127.0.0.1/32";

            oidc = {
              authority = "https://tinyauth.boshi.moe";
              clientId = "radarr";
              clientSecret._secret = config.sops.secrets."radarr-oidc-secret".path;
              userIdentifier = "phos@boshi.moe";
            };
          };
        };
      };
    };

    sops.secrets."radarr-apikey" = { };
    sops.secrets."radarr-oidc-secret" = { };
  };
}
