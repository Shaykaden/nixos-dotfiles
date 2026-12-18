# Services hébergés sur la machine (conteneurs, démons réseau).
{ self, ... }: {
  flake.nixosModules.services = {
    imports = [
      self.nixosModules.beszel-hub
      self.nixosModules.beszel-agent-nas
      self.nixosModules.rootless
      self.nixosModules.tailscale
      self.nixosModules.headscale
      self.nixosModules.headplane
      self.nixosModules.languagetool
      self.nixosModules.profilarr
      self.nixosModules.traefik
      self.nixosModules.tinyauth
      self.nixosModules.nixflix
      self.nixosModules.seerr
      self.nixosModules.plex
      self.nixosModules.qui
      self.nixosModules.tracearr
      self.nixosModules.qbittorrent-protonvpn-dynamic-port
      self.nixosModules.crowdsec
    ];
  };
}
