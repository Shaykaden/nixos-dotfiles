# Beszel : rôle « nas » — agent exposé au LAN, le hub distant s'y connecte en SSH.
# Le NAS héberge les quadlets podman rootless : l'agent énumère leurs conteneurs
# via le socket de l'utilisateur partagé (modules/lib/_identity.nix).
{ self, ... }: {
  flake.nixosModules.beszel-agent-nas =
    { identity, ... }:
    let
      serviceUser = identity.containers.user;
      serviceUid = identity.containers.uid;
    in
    {
      imports = [ self.nixosModules.beszel-agent ];

      services.beszel.agent = {
        openFirewall = true;
        environment = {
          LISTEN = "0.0.0.0:45876";
          SERVICE_PATTERNS = "beszel-agent,beszel-hub,crowdsec,crowdsec-firewall-bouncer,headplane,headscale,jellyfin,nix-daemon,plex,prowlarr,qbittorrent,qbittorrent-protonvpn-port-forward,qui,radarr,seerr,sonarr,tailscaled,tinyauth,traefik";
          # Socket de l'utilisateur partagé : il énumère tous les quadlets de cet
          # uid, pas seulement celui d'un service.
          DOCKER_HOST = "unix:///run/rootless-podman.sock";
        };
      };

      # `BindReadOnlyPaths` contourne le 0700 de /run/user/<uid> ; le groupe du
      # compte donne l'accès au socket 0660. Binder le dossier ne marcherait pas.
      systemd.services.beszel-agent = {
        wants = [ "user@${toString serviceUid}.service" ];
        after = [ "user@${toString serviceUid}.service" ];
        serviceConfig = {
          SupplementaryGroups = [ serviceUser ];
          BindReadOnlyPaths = [
            "/run/user/${toString serviceUid}/podman/podman.sock:/run/rootless-podman.sock"
          ];
        };
      };
    };
}
