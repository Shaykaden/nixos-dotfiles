{
  flake.nixosModules.tinyauth =
    { config, identity, ... }:
    let
      dataDir = config.services.tinyauth.dataDir;
    in
    {
      services.tinyauth = {
        enable = true;

        settings = {
          APPURL = "https://tinyauth.${identity.domain}";
          SERVER_ADDRESS = "127.0.0.1";
          SERVER_PORT = 3000;
          AUTH_TRUSTEDPROXIES = "127.0.0.1/32";
          AUTH_SECURECOOKIE = true;

          # utilisateurs dans un secret sops : user:bcrypt[:totp]
          AUTH_USERSFILE = config.sops.secrets."tinyauth/users".path;
          AUTH_USERATTRIBUTES_BOSHI_EMAIL = identity.email;
          AUTH_USERATTRIBUTES_BOSHI_NAME = "boshi";

          # tinyauth est l'IdP OIDC des arrs (issuer = APPURL)
          OIDC_PRIVATEKEYPATH = "${dataDir}/oidc-private.pem";
          OIDC_PUBLICKEYPATH = "${dataDir}/oidc-public.pem";

          OIDC_CLIENTS_RADARR_NAME = "Radarr";
          OIDC_CLIENTS_RADARR_CLIENTID = "radarr";
          OIDC_CLIENTS_RADARR_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_RADARR_TRUSTEDREDIRECTURIS = "https://radarr.${identity.domain}/signin-oidc";

          OIDC_CLIENTS_SONARR_NAME = "Sonarr";
          OIDC_CLIENTS_SONARR_CLIENTID = "sonarr";
          OIDC_CLIENTS_SONARR_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_SONARR_TRUSTEDREDIRECTURIS = "https://sonarr.${identity.domain}/signin-oidc";

          OIDC_CLIENTS_PROFILARR_NAME = "Profilarr";
          OIDC_CLIENTS_PROFILARR_CLIENTID = "profilarr";
          OIDC_CLIENTS_PROFILARR_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_PROFILARR_TRUSTEDREDIRECTURIS = "https://profilarr.${identity.domain}/auth/oidc/callback";

          OIDC_CLIENTS_JELLYFIN_NAME = "Jellyfin";
          OIDC_CLIENTS_JELLYFIN_CLIENTID = "jellyfin";
          OIDC_CLIENTS_JELLYFIN_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_JELLYFIN_TRUSTEDREDIRECTURIS = "https://jellyfin.${identity.domain}/sso/OIDC/Callback/tinyauth";

          OIDC_CLIENTS_QUI_NAME = "qui";
          OIDC_CLIENTS_QUI_CLIENTID = "qui";
          OIDC_CLIENTS_QUI_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_QUI_TRUSTEDREDIRECTURIS = "https://qui.${identity.domain}/api/auth/oidc/callback";

          OIDC_CLIENTS_BESZEL_NAME = "Beszel";
          OIDC_CLIENTS_BESZEL_CLIENTID = "beszel";
          OIDC_CLIENTS_BESZEL_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_BESZEL_TRUSTEDREDIRECTURIS = "https://beszel.${identity.domain}/api/oauth2-redirect";

          OIDC_CLIENTS_TRACEARR_NAME = "Tracearr";
          OIDC_CLIENTS_TRACEARR_CLIENTID = "tracearr";
          OIDC_CLIENTS_TRACEARR_CLIENTSECRETFILE = config.sops.secrets."tinyauth/arrs-oidc-secret".path;
          OIDC_CLIENTS_TRACEARR_TRUSTEDREDIRECTURIS = "https://tracearr.${identity.domain}/api/v1/auth/oauth2/callback/oidc";
        };
      };

      # tinyauth lit ces fichiers lui-même (pas systemd) : le user du service doit y accéder.
      sops.secrets."tinyauth/users" = {
        owner = config.services.tinyauth.user;
        mode = "0400";
        restartUnits = [ "tinyauth.service" ];
      };

      # pas de radarr-config/sonarr-config ici : sops-nix les redémarrerait pendant
      # l'activation, quand les arrs sont déjà arrêtés -> attente API -> status 4
      sops.secrets."tinyauth/arrs-oidc-secret" = {
        owner = config.services.tinyauth.user;
        mode = "0400";
        restartUnits = [ "tinyauth.service" ];
      };
    };
}
