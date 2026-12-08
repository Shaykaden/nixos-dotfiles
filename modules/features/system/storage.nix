# Montage des périphériques (udisks2) : le service, pas l'applet de bureau.
{
  flake.nixosModules.storage = {
    services.udisks2.enable = true;
  };
}
