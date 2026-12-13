# Utilisateur système partagé par les conteneurs quadlet rootless (nom et uid
# dans identity.nix) : un seul manager systemd pour tous les quadlets, donc un
# seul socket podman à exposer (agent beszel). Les états restent séparés, un
# répertoire par service sous /var/lib.
{
  flake.nixosModules.rootless =
    { identity, ... }:
    {
      users.groups.${identity.containers.user}.gid = identity.containers.gid;

      users.users.${identity.containers.user} = {
        isSystemUser = true;
        uid = identity.containers.uid;
        group = identity.containers.user;
        # podman rootless range son stockage (.local/share/containers) ici.
        home = "/var/lib/quadlet";
        createHome = true;
        linger = true;
        autoSubUidGidRange = true;
      };
    };
}
