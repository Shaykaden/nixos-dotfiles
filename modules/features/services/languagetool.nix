# LanguageTool (correcteur grammatical) en conteneur quadlet/Podman, ROOTLESS.
#
# L'image de l'amont (meyay/languagetool) est figée par digest ET récupérée au
# build par `dockerTools.pullImage` : si le digest est faux ou l'image retirée du
# registre, `nix build` échoue. Rien n'est appliqué à moitié au switch.
#
# Rootless : l'unit vit dans le manager systemd de l'utilisateur système partagé
# `containers` (identity.nix), pas dans celui de PID 1. Podman et conmon tournent
# donc sans privilège : une évasion du conteneur ne donne pas root, et l'évasion
# du user namespace ne donne même pas le compte `phos`.
#
# Mise à jour : changer `imageTag`, recalculer `imageDigest` (skopeo inspect) et
# `imageHash` (nix-prefetch-docker, mêmes arguments).
let
  imageName = "docker.io/meyay/languagetool";
  imageTag = "6.8-15";
  # digest du manifeste multi-arch : skopeo inspect --raw docker://<image>:<tag>
  imageDigest = "sha256:c112cc6a8a197b2038245f08a9d81e888fdbfadb5b3a7ff70f3603b447cd232b";
  # sha256 du tarball produit par nix-prefetch-docker (imageName/imageTag identiques)
  imageHash = "sha256-DodsP9lehwXm3IJZCWkr/KIov3m9ZR6GifHdvov+p/c=";

  port = 8081;

  # UID/GID attendu DANS le conteneur : l'entrypoint de l'image tourne en
  # `languagetool` (783) et refuse de chown sans CAP_CHOWN — on ne lui en donne
  # aucune. `keep-id` projette cet uid sur l'utilisateur système, donc les
  # volumes appartiennent à ce dernier et restent inscriptibles.
  containerUid = 783;
  containerGid = 783;

  # État du service, hors du home de l'utilisateur partagé : un `podman system
  # reset` du manager n'emporte alors pas les modèles téléchargés.
  dataDir = "/var/lib/languagetool";
in
{
  flake.nixosModules.languagetool =
    {
      config,
      identity,
      lib,
      pkgs,
      ...
    }:
    let
      serviceUser = identity.containers.user;
      serviceUid = config.users.users.${serviceUser}.uid;
    in
    {
      # /ngrams (modèles ngram) et /fasttext (modèle d'identification de langue)
      # sont téléchargés au premier démarrage : les deux doivent exister et être
      # inscriptibles par le service, sinon le conteneur sort en erreur (racine
      # en lecture seule). Le parent aussi : en 0700 il rend le compte de service
      # incapable d'y entrer (et podman échoue sur `statfs`).
      systemd.tmpfiles.rules = [
        "d ${dataDir} 0750 ${serviceUser} ${serviceUser} -"
        "d ${dataDir}/ngrams 0750 ${serviceUser} ${serviceUser} -"
        "d ${dataDir}/fasttext 0750 ${serviceUser} ${serviceUser} -"
      ];

      virtualisation.quadlet = {
        enable = true;

        containers.languagetool = {
          # Manager systemd propriétaire de l'unit : c'est CE champ qui rend le
          # conteneur rootless (null = unit système, podman rootful).
          uid = serviceUid;

          # Chargée depuis le store au démarrage (ExecStartPre) et taguée par le
          # hash du store : aucun registre, aucun pull réseau sur la machine.
          imagePackage = pkgs.dockerTools.pullImage {
            inherit imageName imageDigest;
            finalImageName = imageName;
            finalImageTag = imageTag;
            outputHash = imageHash;
            outputHashAlgo = "sha256";
            os = "linux";
          };

          # Quadlet ajoute par défaut `Wants=podman-user-wait-network-online.service`
          # aux unités rootless ; cette unité boucle jusqu'à ce que
          # network-online.target soit actif (jamais ici) et expire au bout de 90 s,
          # ce qui bloquait CHAQUE switch pendant 1 min 30. Inutile pour nous :
          # l'image vient du store et pasta fournit son propre netns.
          quadletConfig.DefaultDependencies = false;

          containerConfig = {
            ContainerName = "languagetool";
            # driver fichier : l'API podman ne relit pas le journal de 783
            LogDriver = "k8s-file";
            # L'image vient du store : ne jamais tenter de pull (ni réseau, ni
            # résolution du registre si le chargement a échoué).
            Pull = "never";
            # Boucle locale uniquement : l'exposition viendra plus tard.
            PublishPort = [ "127.0.0.1:${toString port}:${toString port}" ];
            Environment = [
              "download_ngrams_for_langs=fr,en"
              "LISTEN_PORT=${toString port}"
            ];
            # Identité interne + projection sur l'utilisateur système : le
            # processus n'a aucun privilège hôte.
            User = toString containerUid;
            Group = toString containerGid;
            UserNS = "keep-id:uid=${toString containerUid},gid=${toString containerGid}";
            DropCapability = [ "all" ];
            NoNewPrivileges = true;
            # Racine en lecture seule ; /tmp doit rester exécutable pour la JVM.
            ReadOnly = true;
            Tmpfs = [ "/tmp:exec" ];
            Volume = [
              "${dataDir}/ngrams:/ngrams"
              "${dataDir}/fasttext:/fasttext"
            ];
          };

          serviceConfig = {
            Restart = "always";
            RestartSec = "10s";
            # Le premier démarrage télécharge les ngrams fr+en avant de lancer
            # java : largement au-delà des 90 s par défaut de systemd.
            TimeoutStartSec = "1800s";
          };
        };
      };

      # Socket podman de l'utilisateur partagé, pour l'agent beszel de l'hôte :
      # il énumère tous les quadlets de cet uid, pas seulement languagetool.
      # `BindReadOnlyPaths` contourne le 0700 de /run/user/<uid> ; le groupe
      # donne l'accès au socket 0660.
      services.beszel.agent.environment = lib.mkIf config.services.beszel.agent.enable {
        DOCKER_HOST = "unix:///run/rootless-podman.sock";
      };

      systemd.services.beszel-agent = lib.mkIf config.services.beszel.agent.enable {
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
