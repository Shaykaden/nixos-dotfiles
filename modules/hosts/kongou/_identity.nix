# Identité de l'hôte kongou : les seules valeurs propres à cette machine.
# La logique commune vit dans modules/lib/_identity.nix, qui dérive aussi
# home, dotfiles, sopsAgeKey, sopsFile et complète `lan.allowList`.
#
# Ce que chaque clé pilote (impact) :
#   domain      -> sous-domaines de tous les services exposés (Traefik,
#                  Tinyauth, Headscale, Beszel, arrs) et domaine du tailnet
#   email       -> identifiant OIDC des arrs (Radarr, Sonarr, Jellyfin) et qui
#   acmeEmail   -> compte Let's Encrypt / DNS-01 Porkbun de Traefik
#   username    -> compte humain : propriétaire des secrets sops, linger,
#                  socket podman rootless
#   hostName    -> nom réseau de la machine (`kongou`)
#   lan.allowList -> plages sources autorisées par le middleware Traefik
#                  `lan-only` : réseau local, plage IPv6 du quartier et VPN
#                  tailnet (la lib ajoute ce dernier s'il manque)
#   containers  -> compte système partagé par les conteneurs quadlet rootless
#                  (`podman`, uid/gid fixes) : manager systemd unique et
#                  socket podman exposé à l'agent Beszel, Profilarr, Tracearr,
#                  LanguageTool
import ../../lib/_identity.nix {
  domain = "boshi.moe";
  email = "kongou@boshi.moe"; # TODO : adresse réelle pour l'identifiant OIDC des arrs
  acmeEmail = "porkbun.phoenix034@passmail.net";
  username = "kongou";
  hostName = "kongou";
  lan.allowList = [
    "127.0.0.1/32"
    "::1/128"
    "192.168.1.0/24" # TODO : à ajuster selon la box du NAS
    "2001:861:3a06:2be0::/64"
    "100.64.0.0/10"
  ];
  containers = {
    user = "podman";
    uid = 784;
    gid = 986;
  };
}
