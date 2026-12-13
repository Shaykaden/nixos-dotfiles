# Services hébergés sur la machine (conteneurs, démons réseau).
{ self, ... }: {
  flake.nixosModules.services = {
    imports = [
      self.nixosModules.beszel-hub
      self.nixosModules.languagetool
      self.nixosModules.traefik
      self.nixosModules.tinyauth
      #self.nixosModules.nixflix
      self.nixosModules.crowdsec
    ];
  };
}
