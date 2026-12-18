# Machine qui héberge les services (NAS) : socle sans bureau + services choisis.
# Un profil ne fait qu'importer des catégories : aucune configuration concrète ici.
{ self, ... }: {
  flake.nixosModules.nas = {
    imports = [
      self.nixosModules.base
      self.nixosModules.services
    ];
  };

  flake.homeModules.nas = {
    imports = [
      self.homeModules.base
      self.homeModules.botlg
    ];
  };
}
