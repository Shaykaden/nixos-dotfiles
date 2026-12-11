# Beszel : hub web + agent local (système, conteneurs, SMART).
{
  flake.nixosModules.beszel = {
    services.beszel = {
      hub = {
        enable = true;
        host = "127.0.0.1";
        port = 8090;
      };

      agent = {
        enable = true;
        environment.LISTEN = "127.0.0.1:45876";
        smartmon.enable = true;
      };
    };
  };
}
