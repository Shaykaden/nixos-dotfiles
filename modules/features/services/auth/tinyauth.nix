{
  flake.nixosModules.tinyauth =
    { config, ... }:
    {
      services.tinyauth = {
        enable = true;

        # TINYAUTH_OAUTH_PROVIDERS_POCKETID_* (client id/secret + endpoints) :
        # le login passe uniquement par Pocket ID, donc pas de local users.
        environmentFile = config.sops.secrets."tinyauth-env".path;

        settings = {
          APPURL = "https://tinyauth.boshi.moe";
          SERVER_ADDRESS = "127.0.0.1";
          SERVER_PORT = 3000;
          AUTH_TRUSTEDPROXIES = "127.0.0.1/32";
          AUTH_SECURECOOKIE = true;
          OAUTH_AUTOREDIRECT = "pocketid";
        };
      };

      sops.secrets."tinyauth-env" = {
        restartUnits = [ "tinyauth.service" ];
      };
    };
}
