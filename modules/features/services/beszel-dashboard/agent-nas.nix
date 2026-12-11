# Beszel : rôle « nas » — agent exposé au LAN, le hub distant s'y connecte en SSH.
{ self, ... }: {
  flake.nixosModules.beszel-agent-nas = {
    imports = [ self.nixosModules.beszel-agent ];

    services.beszel.agent = {
      openFirewall = true;
      environment = {
        LISTEN = "0.0.0.0:45876";
        SERVICE_PATTERNS = "traefik,crowdsec,crowdsec-firewall-bouncer,home-manager-*,nix-daemon";
      };
    };
  };
}
