# UI d'administration de Headscale. Agent désactivé : il rejoindrait le tailnet
# comme un nœud.
{
  flake.nixosModules.headplane =
    { config, identity, ... }:
    {
      services.headplane = {
        enable = true;
        settings = {
          server = {
            host = "127.0.0.1";
            port = 3001;
            base_url = "https://headplane.${identity.domain}";
            cookie_secret_path = config.sops.secrets."headscale/cookie-secret".path;
          };
        };
      };

      sops.secrets."headscale/cookie-secret" = {
        owner = config.services.headscale.user;
        mode = "0400";
        restartUnits = [ "headplane.service" ];
      };
    };
}
