# Identité partagée par tous les modules (NixOS et home-manager).
#
# Un seul fichier porte la logique (dérivations, valeurs par défaut) ; chaque
# hôte fournit ses propres valeurs via `modules/hosts/<hôte>/_identity.nix` ->
# `import ../../lib/_identity.nix { ... }`. Toute clé fournie par l'hôte prime.
#
# Contrat de clés (à respecter par chaque hôte) :
#   domain      domaine racine de tous les services exposés (obligatoire)
#   email       identifiant OIDC des arrs et de qui (obligatoire)
#   acmeEmail   compte ACME de Traefik (obligatoire)
#   username    compte humain de la machine (obligatoire)
#   hostName    nom réseau de l'hôte (obligatoire)
#   lan.allowList  plages sources complètes autorisées par le middleware
#                  Traefik `lan-only` (réseau local, IPv6 du quartier, VPN
#                  tailnet) ; `lan` est le sous-ensemble d'accès LAN.
#   containers  compte système partagé par les conteneurs quadlet rootless :
#               `user` (nom), `uid`, `gid`. Un seul manager systemd et un seul
#               socket podman ; uid fixe car quadlet-nix en a besoin à
#               l'évaluation, gid figé dans /var/lib/nixos/gid-map.
#
# Dérivé (ne pas fournir côté hôte) : home, dotfiles, sopsAgeKey (clé age de
# déchiffrement systèmes, celle du compte humain) et sopsFile (secrets.yaml à
# la racine du dépôt, à passer en `sops.defaultSopsFile` côté NixOS).
{ domain, ... }@host:
let
  username = host.username;
  home = "/home/${username}";
in
{
  inherit domain username home;
  email = host.email;
  acmeEmail = host.acmeEmail;
  hostName = host.hostName;
  dotfiles = "${home}/dotfiles";
  sopsAgeKey = "${home}/.config/sops/age/keys.txt";
  sopsFile = ../../secrets.yaml;

  # Plages du middleware Traefik `lan-only` (traefik.nix) : le VPN tailnet vaut
  # accès LAN sur toutes les machines, donc la lib l'ajoute si l'hôte l'a oublié.
  lan.allowList =
    let
      base = host.lan.allowList or [ ];
      tailnet = "100.64.0.0/10";
    in
    base ++ (if builtins.elem tailnet base then [ ] else [ tailnet ]);

  containers = host.containers;
}
