# Services hébergés sur la machine (conteneurs, démons réseau).
{ self, ... }: {
  flake.nixosModules.services = {
    imports = [
      self.nixosModules.beszel
      self.nixosModules.languagetool
      self.nixosModules.traefik
      self.nixosModules.crowdsec
    ];
  };
}
