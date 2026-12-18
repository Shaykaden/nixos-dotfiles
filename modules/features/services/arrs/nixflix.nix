{ inputs, ... }: {
  flake.nixosModules.nixflix =
    {
      config,
      lib,
      identity,
      pkgs,
      ...
    }:
    {
      imports = [ inputs.nixflix.nixosModules.default ];

      nixflix = {
        enable = true;
        mediaDir = "/mnt/data/arrs/media";
        downloadsDir = "/mnt/data/arrs/torrent";

        # serviceDependencies = [ "tailscale.service" ]; # A voir quand je pourrais l'ajouter

        radarr = {
          enable = true;
          mediaDirs = [
            "${toString config.nixflix.mediaDir}/films"
            "${toString config.nixflix.mediaDir}/films-animation"
            "${toString config.nixflix.mediaDir}/films-papa"
            "${toString config.nixflix.mediaDir}/films-misc"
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
            "${toString config.nixflix.mediaDir}/series-animes"
            "${toString config.nixflix.mediaDir}/series-custom"
            "${toString config.nixflix.mediaDir}/series-misc"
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

        jellyfin = {
          enable = true;
          apiKey._secret = config.sops.secrets."arrs/jellyfin/apikey".path;

          # compte local de secours ; l'accès quotidien passe par le SSO
          users.admin = {
            password._secret = config.sops.secrets."arrs/jellyfin/admin-password".path;
            policy.isAdministrator = true;
          };

          # Movies/Shows par défaut (radarr/sonarr) remplacés par 4 bibliothèques
          libraries = {
            Movies = lib.mkForce null;
            Shows = lib.mkForce null;

            Films = {
              collectionType = "movies";
              paths = [ "${toString config.nixflix.mediaDir}/films" ];
            };
            "Films d'animation" = {
              collectionType = "movies";
              paths = [ "${toString config.nixflix.mediaDir}/films-animation" ];
            };
            "Films Papa" = {
              collectionType = "movies";
              paths = [ "${toString config.nixflix.mediaDir}/films-papa" ];
            };
            "Films misc" = {
              collectionType = "movies";
              paths = [ "${toString config.nixflix.mediaDir}/films-misc" ];
            };
            "Séries" = {
              collectionType = "tvshows";
              paths = [ "${toString config.nixflix.mediaDir}/series" ];
            };
            Animes = {
              collectionType = "tvshows";
              paths = [ "${toString config.nixflix.mediaDir}/series-animes" ];
            };
            "Séries custom" = {
              collectionType = "tvshows";
              paths = [ "${toString config.nixflix.mediaDir}/series-custom" ];
            };
            "Séries misc" = {
              collectionType = "tvshows";
              paths = [ "${toString config.nixflix.mediaDir}/series-misc" ];
            };
          };

          system = {
            preferredMetadataLanguage = "fr";
            metadataCountryCode = "FR";
            uiCulture = "fr";
          };

          encoding.hardwareAccelerationType = "qsv";
          network.knownProxies = [ "127.0.0.1" ];

          branding = {
            loginDisclaimer = ''
              <!-- oidc-sso-buttons:start -->
              <div id="oidc-sso-buttons" class="readOnlyContent">
                <a class="raised button-submit block emby-button oidc-sso-btn" target="_self" data-provider="tinyauth" href="/sso/OIDC/Start/tinyauth"><span>Tinyauth</span></a>
              </div>
              <!-- oidc-sso-buttons:end -->
            '';
            customCss = ''
              /* oidc-sso-buttons:start */
              .readOnlyContent:has(#oidc-sso-buttons){display:flex;flex-direction:column}
              .readOnlyContent:has(#oidc-sso-buttons) .loginDisclaimerContainer{order:-1}
              .loginDisclaimerContainer:has(#oidc-sso-buttons),.loginDisclaimerContainer:has(#oidc-sso-buttons) .loginDisclaimer{display:block;width:100%;margin:0;padding:0}
              #oidc-sso-buttons{width:100%;margin:0}
              #oidc-sso-buttons a.oidc-sso-btn{display:flex;align-items:center;justify-content:center;width:100%;box-sizing:border-box;margin:0 0 .25em;padding:1.05em 1em;line-height:1;color:#fff;text-decoration:none;text-align:center}
              /* oidc-sso-buttons:end */
            '';
          };

          # plugin compatible Jellyfin 12 (celui de 9p4 est archivé en 10.11)
          plugins."SSO-OIDC-Authentication" = {
            enable = true;
            config = {
              ServerBaseUrl = "https://jellyfin.${identity.domain}";
              DefaultRoleName = "admin";
              RoleMappings = [
                {
                  RoleName = "admin";
                  IsAdmin = true;
                  EnableAllLibraries = true;
                }
              ];
              Providers = [
                {
                  ProviderId = "tinyauth";
                  DisplayName = "Tinyauth";
                  Authority = "https://tinyauth.${identity.domain}";
                  ClientId = "jellyfin";
                  ClientSecret._secret = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
                  Enabled = true;
                }
              ];
            };
          };

          plugins."Intro Skipper".enable = true;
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

        # TODO : a activer une fois jellyfin ajouté
        #seerr = {
        #  enable = true;
        #  apiKey._secret = config.sops.secrets."arrs/seerr/apikey".path;
        #  jellyfin.hostname = "https://jellyfin.${identity.domain}";
        #};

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

        notif.notifiarr = {
          apiKey._secret = config.sops.secrets."arrs/notifiarr/apikey".path;
          sonarr = {
            enable = true;
            onDownload = true;
            onGrab = false;
            onUpgrade = false;
            onImportComplete = false;
            onRename = false;
            onSeriesAdd = false;
            onSeriesDelete = false;
            onEpisodeFileDelete = false;
            onEpisodeFileDeleteForUpgrade = false;
            onApplicationUpdate = false;
            onManualInteractionRequired = false;
          };
          radarr = {
            enable = true;
            onDownload = true;
            onGrab = false;
            onUpgrade = false;
            onRename = false;
            onMovieAdded = false;
            onMovieDelete = false;
            onMovieFileDelete = false;
            onMovieFileDeleteForUpgrade = false;
            onApplicationUpdate = false;
            onManualInteractionRequired = false;
          };
        };
      };

      systemd.services.jellyfin.environment.LIBVA_DRIVER_NAME = "iHD";

      # iGPU Intel (QSV) : pilote VA-API iHD + runtime oneVPL pour jellyfin-ffmpeg
      hardware.graphics.extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
      ];

      sops.secrets."arrs/radarr/apikey" = { };
      sops.secrets."arrs/sonarr/apikey" = { };
      sops.secrets."arrs/prowlarr/apikey" = { };
      sops.secrets."arrs/jellyfin/apikey" = { };
      sops.secrets."arrs/jellyfin/admin-password" = { };
      sops.secrets."arrs/seerr/apikey" = { };
      sops.secrets."tinyauth/arrs-oidc-secret" = { };
      sops.secrets."arrs/notifiarr/apikey" = { };
      # wg-quick.conf du fournisseur, lu au démarrage par l'unité du namespace
      sops.secrets."vpn/wg-conf" = { };

      # un token tourné est poussé au switch suivant (ou `systemctl restart
      # prowlarr-indexers`) : pas de restartUnits, l'activation arrête prowlarr
      sops.secrets."arrs/prowlarr/indexer-token/c411" = { };
      sops.secrets."arrs/prowlarr/indexer-token/tos" = { };
    };
}
