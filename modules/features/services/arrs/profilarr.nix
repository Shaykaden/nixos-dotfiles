# Profilarr (gestion des quality profiles et custom formats Radarr/Sonarr) et son
# parser, en conteneurs quadlet/Podman ROOTLESS sous l'utilisateur système partagé
# `podman` (modules/lib/_identity.nix) : même manager systemd, même socket podman pour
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
      lib,
      pkgs,
      ...
    }:
    let
      tag = "2.3.1";
      port = config.services.profilarr.port;
      dataDir = "/var/lib/profilarr";

      containerUid = 1000;

      serviceUser = identity.containers.user;
      serviceUid = config.users.users.${serviceUser}.uid;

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
      options.services.profilarr.port = lib.mkOption {
        type = lib.types.port;
        default = 6868;
        description = "Port publié sur la boucle locale, où Traefik se connecte.";
      };

      config = {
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
            imagePackage =
              pullImage "ghcr.io/dictionarry-hub/profilarr-parser"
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
            imagePackage =
              pullImage "ghcr.io/dictionarry-hub/profilarr"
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
              # Le module podman de NixOS pose default_sysctls = net.ipv4.ping_group_range=0 0
              # (clé exigée par crun) : avec `keep-id` le gid 0 du conteneur n'est
              # pas mappé et l'écriture échoue (EINVAL). On écrit le gid que le
              # conteneur utilise réellement. Guillemets obligatoires : le
              # générateur coupe la valeur à l'espace sinon.
              Sysctl = [ ''"net.ipv4.ping_group_range=${toString containerUid} ${toString containerUid}"'' ];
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
      };
    };
}
