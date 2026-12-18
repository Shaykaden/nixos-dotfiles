# Beszel : rôle « pc » — agent joignable depuis le hub (kongou) via le tailnet.
{ self, ... }: {
  flake.nixosModules.beszel-agent-pc = {
    imports = [ self.nixosModules.beszel-agent ];

    services.beszel.agent = {
      openFirewall = true;
      environment.LISTEN = "0.0.0.0:45876";
    };
  };
}
