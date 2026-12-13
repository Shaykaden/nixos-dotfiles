# qui : WebUI alternative pour qBittorrent (multi-instances). OIDC natif sur
# tinyauth, comme les arrs ; l'instance qBittorrent n'a pas de réglage
# déclaratif (ligne en base), elle s'ajoute depuis l'UI.
{
  flake.nixosModules.qui =
    {
      config,
      identity,
      ...
    }:
    {
      services.qui = {
        enable = true;
        secretFile = config.sops.secrets."qui/session-secret".path;

        settings = {
          allowedHosts = [ "qui.${identity.domain}" ];
          disableSelfUpdate = true;

          oidcEnabled = true;
          oidcIssuer = "https://tinyauth.${identity.domain}";
          oidcClientId = "qui";
          oidcRedirectUrl = "https://qui.${identity.domain}/api/auth/oidc/callback";
          oidcAllowedEmail = identity.email;
          oidcDisableBuiltInLogin = true;
        };
      };

      # Même secret client OIDC que les arrs. `settings` ne peut pas le porter
      # (store public) : qui le lit dans un fichier d'environnement rendu par sops.
      sops.templates."qui-env".content = "QUI__OIDC_CLIENT_SECRET=${
        config.sops.placeholder."tinyauth/arrs-oidc-secret"
      }";

      # qui refuse de démarrer si l'issuer OIDC est injoignable
      systemd.services.qui = {
        after = [
          "traefik.service"
          "tinyauth.service"
        ];
        wants = [
          "traefik.service"
          "tinyauth.service"
        ];
        serviceConfig.EnvironmentFile = config.sops.templates."qui-env".path;
      };

      sops.secrets."qui/session-secret" = { };
    };
}
