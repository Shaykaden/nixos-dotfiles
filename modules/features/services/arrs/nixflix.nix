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
        mediaDirs = [
          "${toString config.nixflix.mediaDir}/films"
          "${toString config.nixflix.mediaDir}/films-animation"
        ];
        config = {
          apiKey._secret = config.sops.secrets."arrs/radarr/apikey".path;
          mediaManagement.downloadPropersAndRepacks = "doNotPrefer";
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
              clientSecret._secret = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
              userIdentifier = identity.email;
            };
          };
        };
      };

      sonarr = {
        enable = true;
        mediaDirs = [
          "${toString config.nixflix.mediaDir}/series"
          "${toString config.nixflix.mediaDir}/animes"
        ];
        config = {
          apiKey._secret = config.sops.secrets."arrs/sonarr/apikey".path;
          mediaManagement.downloadPropersAndRepacks = "doNotPrefer";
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
              clientSecret._secret = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
              userIdentifier = identity.email;
            };
          };
        };
      };

      # Pas d'OIDC natif sur Prowlarr : auth déléguée au proxy (tinyauth en forward-auth).
      prowlarr = {
        enable = true;
        config = {
          apiKey._secret = config.sops.secrets."arrs/prowlarr/apikey".path;
          hostConfig = {
            applicationUrl = "https://prowlarr.${identity.domain}";
            authenticationMethod = "external";
            authenticationRequired = "enabled";
            username = null;
            password = null;
            trustedNetworks = "127.0.0.1/32";
          };

          indexers = [
            {
              name = "C411";
              apiKey._secret = config.sops.secrets."arrs/prowlarr/indexer-token/c411".path;
            }
            {
              name = "The Old School (API)";
              apiKey._secret = config.sops.secrets."arrs/prowlarr/indexer-token/tos".path;
            }
          ];
        };
      };

      # WireGuard : qBittorrent sort par le tunnel, l'hôte et les arrs restent
      # sur le réseau normal.
      vpn = {
        enable = true;
        wgConfFile = config.sops.secrets."vpn/wg-conf".path;
      };

      torrentClients.qbittorrent = {
        enable = true;
        # le défaut vaut `downloadsDir` global + /torrent (…/torrent/torrent)
        downloadsDir = toString config.nixflix.downloadsDir;

        serverConfig = {
          LegalNotice.Accepted = true;

          # le port d'écoute vient de NAT-PMP : réannoncer quand il change
          BitTorrent.Session.ReannounceWhenAddressChanged = true;

          # Auth déléguée à Traefik (tinyauth) : plus de second login.
          Preferences.WebUI = {
            LocalHostAuth = false;
            # sous confinement, Traefik et les arrs arrivent par le pont
            # WireGuard : bypass pour ce seul réseau
            AuthSubnetWhitelistEnabled = true;
            AuthSubnetWhitelist = "192.168.15.0/24";
            Locale = "fr";
          };
        };
      };

      # host, port, catégories et mappings sont dérivés de
      # `torrentClients.qbittorrent` ; si la WebUI reçoit un mot de passe, il
      # faudra le fournir ici en `_secret`
      downloadarr.qbittorrent.enable = true;
    };

    sops.secrets."arrs/radarr/apikey" = { };
    sops.secrets."arrs/sonarr/apikey" = { };
    sops.secrets."arrs/prowlarr/apikey" = { };
    sops.secrets."tinyauth/arrs-oidc-secret" = { };
    # wg-quick.conf du fournisseur, lu au démarrage par l'unité du namespace
    sops.secrets."vpn/wg-conf" = { };

    # un token tourné est poussé au switch suivant (ou `systemctl restart
    # prowlarr-indexers`) : pas de restartUnits, l'activation arrête prowlarr
    sops.secrets."arrs/prowlarr/indexer-token/c411" = { };
    sops.secrets."arrs/prowlarr/indexer-token/tos" = { };
  };
}
