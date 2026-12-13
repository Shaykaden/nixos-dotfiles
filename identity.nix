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
  # seul manager systemd (user@784) et un seul socket podman à exposer.
  # uid fixe (et non alloué) parce que quadlet-nix en a besoin à l'évaluation
  # pour choisir le manager systemd.
  containers = {
    user = "podman";
    uid = 784;
    # Valeur réellement attribuée par l'allocateur NixOS et figée dans
    # /var/lib/nixos/gid-map : avec mutableUsers, un changement de gid n'est
    # jamais réappliqué (seulement signalé), donc la déclarer évite la dérive.
    gid = 986;
  };
}
