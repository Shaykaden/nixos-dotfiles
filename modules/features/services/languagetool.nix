# LanguageTool (correcteur grammatical) en conteneur quadlet/Podman, ROOTLESS.
#
# L'image de l'amont (meyay/languagetool) est figée par digest ET récupérée au
# build par `dockerTools.pullImage` : si le digest est faux ou l'image retirée du
# registre, `nix build` échoue. Rien n'est appliqué à moitié au switch.
#
# Rootless : les units vivent dans le manager systemd de l'utilisateur système
# `languagetool` (uid = ...), pas dans celui de PID 1. Podman et conmon tournent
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
  # aucune. `keep-id` projette cet uid sur l'utilisateur système ci-dessous, donc
  # les volumes appartiennent à ce dernier et restent inscriptibles.
  containerUid = 783;
  containerGid = 783;

  # Home du service : podman rootless y range son stockage
  # (.local/share/containers) à côté des modèles téléchargés.
  dataDir = "/var/lib/languagetool";
  ngram = "fr,en";
in
{
  flake.nixosModules.languagetool =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # Utilisateur sans shell ni mot de passe, propriétaire de tout l'état du
      # service. `linger` démarre son manager systemd au boot, sans session.
      # uid/gid fixés à 783 (et non alloués dynamiquement) parce que quadlet-nix
      # en a besoin à l'évaluation pour choisir le manager systemd.
      users.groups.languagetool.gid = containerGid;
      users.users.languagetool = {
        isSystemUser = true;
        uid = containerUid;
        group = "languagetool";
        home = dataDir;
        createHome = true;
        linger = true;
        autoSubUidGidRange = true;
      };

      # /ngrams (modèles ngram) et /fasttext (modèle d'identification de langue)
      # sont téléchargés au premier démarrage : les deux doivent exister et être
      # inscriptibles par le service, sinon le conteneur sort en erreur (racine
      # en lecture seule).
      systemd.tmpfiles.rules = [
        "d ${dataDir}/ngrams 0750 languagetool languagetool -"
        "d ${dataDir}/fasttext 0750 languagetool languagetool -"
      ];

      virtualisation.quadlet = {
        enable = true;

        containers.languagetool = {
          # Manager systemd propriétaire de l'unit : c'est CE champ qui rend le
          # conteneur rootless (null = unit système, podman rootful).
          uid = config.users.users.languagetool.uid;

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

      # Socket de ce conteneur pour l'agent beszel de l'hôte. `BindReadOnlyPaths`
      # contourne le 0700 de /run/user/783 ; le groupe donne l'accès au socket 0660.
      services.beszel.agent.environment = lib.mkIf config.services.beszel.agent.enable {
        DOCKER_HOST = "unix:///run/languagetool-podman.sock";
      };

      systemd.services.beszel-agent = lib.mkIf config.services.beszel.agent.enable {
        wants = [ "user@783.service" ];
        after = [ "user@783.service" ];
        serviceConfig = {
          SupplementaryGroups = [ "languagetool" ];
          BindReadOnlyPaths = [
            "/run/user/783/podman/podman.sock:/run/languagetool-podman.sock"
          ];
        };
      };
    };
}
