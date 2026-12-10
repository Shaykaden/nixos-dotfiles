# Services hébergés sur la machine (conteneurs, démons réseau).
{ self, ... }: {
  flake.nixosModules.services = {
    imports = [
      self.nixosModules.languagetool
      self.nixosModules.traefik
      self.nixosModules.crowdsec
    ];
  };
}
