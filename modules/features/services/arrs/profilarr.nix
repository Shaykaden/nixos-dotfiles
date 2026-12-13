# Profilarr (gestion des quality profiles et custom formats Radarr/Sonarr) et son
# parser, en conteneurs quadlet/Podman ROOTLESS sous l'utilisateur système partagé
# `containers` (identity.nix) : même manager systemd, même socket podman pour
# l'agent beszel, un seul uid à gérer.
#
# Les deux images sont figées par digest et chargées depuis le store : aucun
# pull au démarrage. Mise à jour : tag + digest (skopeo inspect) + hash
# (nix-prefetch-docker, mêmes arguments).
{
  flake.nixosModules.profilarr =
    {
      config,
      identity,
      pkgs,
      ...
    }:
    let
      tag = "2.3.1";
      port = 6868;
      dataDir = "/var/lib/profilarr";

      # uid `profilarr` de l'image (home = /config). L'entrypoint détecte qu'il
      # n'est pas root et saute useradd/chown ; `keep-id` projette cet uid sur
      # l'utilisateur du service, qui possède déjà `/config`.
      containerUid = 1000;

      serviceUser = identity.containers.user;
      serviceUid = config.users.users.${serviceUser}.uid;

      # Lu par profilarr lui-même via OIDC_CLIENT_SECRET_FILE, donc propriété de
      # l'utilisateur du service (et non de root comme les secrets des *arr).
      oidcSecret = config.sops.secrets."profilarr/oidc-client-secret";

      pullImage =
        imageName: digest: hash:
        pkgs.dockerTools.pullImage {
          inherit imageName;
          imageDigest = digest;
          finalImageName = imageName;
          finalImageTag = tag;
          outputHash = hash;
          outputHashAlgo = "sha256";
          os = "linux";
        };
    in
    {
      # /config : base SQLite, dépôts clonés, backups et logs.
      systemd.tmpfiles.rules = [
        "d ${dataDir} 0750 ${serviceUser} ${serviceUser} -"
      ];

      # Même valeur que le secret OIDC des arrs : tinyauth ne fait qu'une
      # comparaison de chaînes, inutile d'en créer un second.
      sops.secrets."profilarr/oidc-client-secret" = {
        key = "tinyauth/arrs-oidc-secret";
        owner = serviceUser;
        mode = "0400";
      };

      virtualisation.quadlet = {
        enable = true;

        # Réseau dédié : profilarr joint le parser par son nom de conteneur.
        networks.profilarr = {
          uid = serviceUid;
          quadletConfig.DefaultDependencies = false;
        };

        # Facultatif côté amont (test des custom formats et quality profiles),
        # mais sans lui Profilarr masque l'onglet de test : ~50 Mo de RAM.
        containers.profilarr-parser = {
          uid = serviceUid;
          imagePackage = pullImage "ghcr.io/dictionarry-hub/profilarr-parser"
            "sha256:234084df7037e76b98c66f5ab220dc0d10ef8f34145ded57b9af257f057bdda6"
            "sha256-2RhkTdIwAZ5Xyak1UFd2BVcul80dtGltzS3JvhHbkKQ=";

          # Sans ça, chaque unité rootless attend network-online.target pendant
          # 90 s à chaque switch (cf. languagetool.nix).
          quadletConfig.DefaultDependencies = false;

          containerConfig = {
            ContainerName = "profilarr-parser";
            LogDriver = "k8s-file";
            Pull = "never";
            Network = [ "profilarr.network" ];
            ReadOnly = true;
            Tmpfs = [ "/tmp:exec" ];
            DropCapability = [ "all" ];
            NoNewPrivileges = true;
          };

          serviceConfig = {
            Restart = "always";
            RestartSec = "10s";
          };
        };

        containers.profilarr = {
          uid = serviceUid;
          imagePackage = pullImage "ghcr.io/dictionarry-hub/profilarr"
            "sha256:352e42dec74ecfd68d13bb198fbc6d9346e3a8c55003026e1814e59319a2176d"
            "sha256-Bj5eF1RcLfYmfKNN/KDhVt7BKayli5QIy3qecbwuY04=";

          quadletConfig.DefaultDependencies = false;

          containerConfig = {
            ContainerName = "profilarr";
            LogDriver = "k8s-file";
            Pull = "never";
            PublishPort = [ "127.0.0.1:${toString port}:${toString port}" ];
            Network = [ "profilarr.network" ];
            Environment = [
              "TZ=${config.time.timeZone}"
              "PORT=${toString port}"
              # /config contient les clés API des arrs et les backups.
              "UMASK=027"
              # Derrière Traefik : sans ORIGIN, tous les formulaires sont
              # rejetés en « Request blocked: origin mismatch ».
              "ORIGIN=https://profilarr.${identity.domain}"
              # OIDC natif (client tinyauth) : les trois variables ensemble, ou
              # aucune, sinon profilarr refuse de démarrer.
              "OIDC_DISCOVERY_URL=https://tinyauth.${identity.domain}/.well-known/openid-configuration"
              "OIDC_CLIENT_ID=profilarr"
              "OIDC_CLIENT_SECRET_FILE=/run/secrets/oidc-client-secret"
              "PARSER_HOST=profilarr-parser"
              "PARSER_PORT=5000"
            ];
            Volume = [
              "${dataDir}:/config"
              "${oidcSecret.path}:/run/secrets/oidc-client-secret:ro"
            ];
            User = toString containerUid;
            Group = toString containerUid;
            UserNS = "keep-id:uid=${toString containerUid},gid=${toString containerUid}";
            DropCapability = [ "all" ];
            NoNewPrivileges = true;
            ReadOnly = true;
            Tmpfs = [ "/tmp:exec" ];
          };

          serviceConfig = {
            Restart = "always";
            RestartSec = "10s";
            # Le parser ne sert qu'aux tests : profilarr démarre sans lui, mais
            # l'ordre évite les erreurs au premier lancement.
            Requires = [ "profilarr-parser.service" ];
            After = [ "profilarr-parser.service" ];
          };
        };
      };

      # Pas de `restartUnits` sur le secret OIDC : l'activation sops tourne sous
      # PID 1 et ne peut pas redémarrer une unité du manager rootless. Rotation :
      #   sudo -u containers XDG_RUNTIME_DIR=/run/user/783 systemctl --user restart profilarr
      #
      # L'agent beszel voit déjà cet uid : le socket du manager partagé est bindé
      # par languagetool.nix (DOCKER_HOST=unix:///run/containers-podman.sock).
    };
}
