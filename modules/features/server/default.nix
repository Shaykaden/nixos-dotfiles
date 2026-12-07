# Services hébergés sur la machine (conteneurs, démons réseau).
{ self, ... }: {
  flake.nixosModules.server = {
    imports = [
      self.nixosModules.languagetool
    ];
  };

  flake.homeModules.server = {
    imports = [
    ];
  };
}
