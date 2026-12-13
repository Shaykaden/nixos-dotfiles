# Beszel : hub web. `enable` est posé par l'hôte qui l'héberge (un seul par installation).
{
  flake.nixosModules.beszel-hub = { identity, ... }: {
    services.beszel.hub = {
      host = "127.0.0.1";
      port = 8090;
      environment.APP_URL = "https://beszel.${identity.domain}";
    };
  };
}
