# Seerr (demandes) en conteneur quadlet/Podman rootless, hors nixflix (mode Plex).
# Mise à jour : tag + digest (skopeo inspect) + hash (nix-prefetch-docker).
{
  flake.nixosModules.seerr =
    {
      config,
      identity,
      lib,
      pkgs,
      ...
    }:
    let
      tag = "v3.5.2";
      port = config.services.seerrContainer.port;
      dataDir = "/var/lib/seerr";

      containerUid = 1000;

      serviceUser = identity.containers.user;
      serviceUid = config.users.users.${serviceUser}.uid;
    in
    {
      options.services.seerrContainer.port = lib.mkOption {
        type = lib.types.port;
        default = 5055;
        description = "Port publié sur la boucle locale, où Traefik se connecte.";
      };

      config = {
        systemd.tmpfiles.rules = [
          "d ${dataDir} 0750 ${serviceUser} ${serviceUser} -"
        ];

        sops.secrets."arrs/seerr/apikey" = { };

        sops.templates."seerr-env" = {
          content = "API_KEY=${config.sops.placeholder."arrs/seerr/apikey"}";
          owner = serviceUser;
        };

        virtualisation.quadlet.containers.seerr = {
          uid = serviceUid;
          imagePackage = pkgs.dockerTools.pullImage {
            imageName = "ghcr.io/seerr-team/seerr";
            imageDigest = "sha256:aadee014b40e28cf9aa4928bc9d1183a6eb08f8c44d543cddc9efdcb16549be2";
            finalImageName = "ghcr.io/seerr-team/seerr";
            finalImageTag = tag;
            outputHash = "sha256-DnUr31XtTkQql3dnshSwdbH5en+ywYT8ab83ApAq8oA=";
            outputHashAlgo = "sha256";
            os = "linux";
          };

          containerConfig = {
            ContainerName = "seerr";
            LogDriver = "k8s-file";
            Pull = "never";
            PublishPort = [ "127.0.0.1:${toString port}:5055" ];
            DNS = [
              "1.1.1.1"
              "9.9.9.9"
            ];
            Network = [ "pasta:--ipv4-only,--interface,enp0s31f6,-a,10.0.2.2,-n,24,-g,10.0.2.1" ];
            Environment = [
              "TZ=${config.time.timeZone}"
              "API_KEY"
            ];
            Volume = [ "${dataDir}:/app/config" ];
            User = toString containerUid;
            Group = toString containerUid;
            UserNS = "keep-id:uid=${toString containerUid},gid=${toString containerUid}";
            DropCapability = [ "all" ];
            NoNewPrivileges = true;
            ReadOnly = true;
            Tmpfs = [
              "/tmp:exec"
              "/app/.next/cache"
            ];
            Sysctl = [ ''"net.ipv4.ping_group_range=${toString containerUid} ${toString containerUid}"'' ];
          };

          serviceConfig = {
            Restart = "always";
            RestartSec = "10s";
            EnvironmentFile = config.sops.templates."seerr-env".path;
          };
        };
      };
    };
}
