# Beszel : rôle « pc » — hub local et agent joignable en loopback.
# Une seconde machine pc coupe le hub avec `services.beszel.hub.enable = false;`.
{ self, lib, ... }: {
  flake.nixosModules.beszel-agent-pc = {
    imports = [ self.nixosModules.beszel-agent ];

    services.beszel.hub.enable = lib.mkDefault true;

    services.beszel.agent.environment = {
      LISTEN = "127.0.0.1:45876";
    };
  };
}
