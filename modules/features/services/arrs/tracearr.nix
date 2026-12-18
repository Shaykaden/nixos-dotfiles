# Tracearr (monitoring des flux Plex/Jellyfin/Emby) : image supervisée
# tout-en-un (app + TimescaleDB + Redis) en conteneur quadlet/Podman rootless.
# Mise à jour : tag + digest (skopeo inspect) + hash (nix-prefetch-docker).
{
  flake.nixosModules.tracearr =
    {
      config,
      identity,
      lib,
      pkgs,
      ...
    }:
    let
      tag = "supervised-3.3.1";
      port = config.services.tracearr.port;
      dataDir = "/var/lib/tracearr";

      serviceUser = identity.containers.user;
      serviceUid = config.users.users.${serviceUser}.uid;
    in
    {
      options.services.tracearr.port = lib.mkOption {
        type = lib.types.port;
        default = 3010;
        description = "Port publié sur la boucle locale, où Traefik se connecte.";
      };

      config = {
        # Pas de règle `d` pour les sous-dossiers : tmpfiles les remettrait à
        # podman à chaque switch, alors que postgres/redis/tracearr tournent
        # avec les comptes internes de l'image, qui les chowne au démarrage.
        systemd.tmpfiles.rules = [
          "d ${dataDir} 0750 ${serviceUser} ${serviceUser} -"
        ];

        # Tracearr ne lit OIDC_CLIENT_SECRET que dans l'environnement et le
        # module quadlet n'a pas de champ secret : fichier d'env rendu par sops.
        sops.templates."tracearr-env" = {
          content = "OIDC_CLIENT_SECRET=${config.sops.placeholder."tinyauth/arrs-oidc-secret"}";
          owner = serviceUser;
        };

        virtualisation.quadlet.containers.tracearr = {
          uid = serviceUid;
          imagePackage = pkgs.dockerTools.pullImage {
            imageName = "ghcr.io/connorgallopo/tracearr";
            imageDigest = "sha256:74414b49cc979cc34ad2e80c5318253f6a3492f4577109c6f8e0db5fa5faa6ab";
            finalImageName = "ghcr.io/connorgallopo/tracearr";
            finalImageTag = tag;
            outputHash = "sha256-axaGC9pnAqKokkpkaZfeUWuOAqXqHT/ARDuIsrW11JI=";
            outputHashAlgo = "sha256";
            os = "linux";
          };

          containerConfig = {
            ContainerName = "tracearr";
            LogDriver = "k8s-file";
            Pull = "never";
            PublishPort = [ "127.0.0.1:${toString port}:3000" ];
            # Entrypoint en root (userns) qui bascule sur postgres/redis/tracearr :
            # pas de keep-id ni de DropCapability ici. Limite mémoire requise par
            # l'image (tuning TimescaleDB/Node dérivé du cgroup).
            Memory = "3g";
            ShmSize = "512m";
            Ulimit = [ "nofile=65536:65536" ];
            # resolv.conf de pasta pointe d'abord vers 169.254.1.1 (dns-forward
            # podman), injoignable dans ce netns statique : chaque résolution
            # attendait 5 s avant de basculer sur le serveur suivant.
            DNS = [
              "1.1.1.1"
              "9.9.9.9"
            ];
            # netns fixe : au boot pasta copiait l'IP et les routes de wg-br
            # (namespace VPN, seule interface routée avant le bail DHCP) et le
            # conteneur restait sans route par défaut.
            Network = [ "pasta:--ipv4-only,--interface,enp0s31f6,-a,10.0.2.2,-n,24,-g,10.0.2.1" ];
            Environment = [
              "TZ=${config.time.timeZone}"
              "TRUST_PROXY=true"
              "OIDC_ISSUER_URL=https://tinyauth.${identity.domain}"
              "OIDC_CLIENT_ID=tracearr"
              "OIDC_PROVIDER_NAME=Tinyauth"
              # pas de valeur ici : podman relit la variable de l'unité
              "OIDC_CLIENT_SECRET"
            ];
            Volume = [
              "${dataDir}/postgres:/data/postgres"
              "${dataDir}/redis:/data/redis"
              "${dataDir}/tracearr:/data/tracearr"
              "${dataDir}/backup:/data/backup"
            ];
          };

          serviceConfig = {
            Restart = "always";
            RestartSec = "10s";
            EnvironmentFile = config.sops.templates."tracearr-env".path;
            TimeoutStartSec = "300s";
          };
        };
      };
    };
}
