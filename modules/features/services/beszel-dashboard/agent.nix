# Beszel : agent système, socle commun aux rôles `pc` et `nas`.
# LISTEN et SERVICE_PATTERNS sont posés par le rôle ; le socket podman vient de
# l'utilisateur partagé des quadlets rootless (modules/lib/_identity.nix).
{
  flake.nixosModules.beszel-agent =
    {
      config,
      identity,
      lib,
      ...
    }:
    let
      # Lu depuis identity et non `config.users.users` : le module beszel définit
      # lui-même `users.users`, la lecture croisée récurse à l'éval.
      serviceUser = identity.containers.user;
      serviceUid = identity.containers.uid;
    in
    {
      services.beszel.agent = {
        enable = true;
        environmentFile = config.sops.secrets."beszel-agent-env".path;
        smartmon.enable = true;

        # Socket de l'utilisateur partagé : il énumère tous les quadlets de cet
        # uid, pas seulement celui d'un service.
        environment.DOCKER_HOST = "unix:///run/rootless-podman.sock";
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

      sops = {
        age.keyFile = lib.mkDefault identity.sopsAgeKey;
        defaultSopsFile = lib.mkDefault ../../../../secrets.yaml;

        # KEY=ssh-ed25519 … fournie par le hub (Add System).
        secrets."beszel-agent-env" = {
          owner = "root";
          group = "beszel-agent";
          mode = "0640";
          restartUnits = [ "beszel-agent.service" ];
        };
      };
    };
}
