# Beszel : hub web.
{
  flake.nixosModules.beszel-hub = { identity, ... }: {
    services.beszel.hub = {
      enable = true;
      host = "127.0.0.1";
      port = 8090;
      environment.APP_URL = "https://beszel.${identity.domain}";
      environment.USER_CREATION = "true";
    };
  };
}
