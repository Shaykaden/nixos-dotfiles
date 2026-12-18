# Utilisateur système partagé par les conteneurs quadlet rootless (nom et uid
# dans modules/lib/_identity.nix) : un seul manager systemd pour tous les quadlets, donc un
# seul socket podman à exposer (agent beszel). Les états restent séparés, un
# répertoire par service sous /var/lib.
{
  flake.nixosModules.rootless =
    { identity, ... }:
    {
      # podman-user-wait-network-online.service (Wants/After posé par quadlet
      # sur chaque conteneur rootless) sonde network-online.target : sans lui
      # démarrer, l'unité expire après 90 s à chaque démarrage.
      systemd.targets.network-online.wantedBy = [ "multi-user.target" ];

      users.groups.${identity.containers.user}.gid = identity.containers.gid;

      users.users.${identity.containers.user} = {
        isSystemUser = true;
        uid = identity.containers.uid;
        group = identity.containers.user;
        # podman rootless range son stockage (.local/share/containers) ici.
        home = "/var/lib/podman";
        createHome = true;
        linger = true;
        # Plage subuid/subgid allouée par NixOS (/etc/subuid) : keep-id en dérive
        # le mapping des gid du conteneur, donc elle doit rester unique pour ce
        # compte (jamais de plage déclarée en plus).
        autoSubUidGidRange = true;
      };
    };
}
