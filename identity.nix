# Valeurs partagées par tous les modules (NixOS et home-manager).
let
  domain = "boshi.moe";
  username = "phos";
  home = "/home/${username}";
in
{
  inherit domain username home;
  email = "boshi@${domain}";
  acmeEmail = "porkbun.phoenix034@passmail.net";
  dotfiles = "${home}/dotfiles";

  # Utilisateur système partagé par tous les conteneurs quadlet rootless : un
  # seul manager systemd (user@783) et un seul socket podman à exposer.
  # uid fixe (et non alloué) parce que quadlet-nix en a besoin à l'évaluation
  # pour choisir le manager, et que les fichiers gardent leur propriétaire au
  # renommage tant que le numéro ne bouge pas.
  containers = {
    user = "containers";
    uid = 783;
    gid = 783;
  };
}
