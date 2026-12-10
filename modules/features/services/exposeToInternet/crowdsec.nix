# CrowdSec : lit l'access log JSON de Traefik, bannit en L3 via le bouncer firewall.
{
  flake.nixosModules.crowdsec =
    { config, ... }:
    let
      capiCredentials = "${config.services.crowdsec.settings.config.config_paths.data_dir}/online_api_credentials.yaml";
    in
    {
      services.crowdsec = {
        enable = true;
        autoUpdateService = true;

        # `linux` apporte les parsers s00 de base (syslog-logs) : sans eux le
        # datasource `file` laisse evt.Parsed vide et traefik-logs ne matche
        # jamais. Il apporte aussi sshd + geoip + whitelist-good-actors.
        hub.collections = [
          "crowdsecurity/linux"
          "crowdsecurity/traefik"
          # 4 scénarios de flood HTTP (URI aléatoires, cache-buster, UA qui
          # change, version HTTP invalide) — s'appuie sur http-logs + l'UA.
          "crowdsecurity/http-dos"
        ];
        # jamais bannir le RFC1918 / loopback (NAT hairpin du modem)
        hub.parsers = [ "crowdsecurity/whitelists" ];

        settings = {
          # blocklist communautaire : `cscli capi register` est joué par
          # crowdsec-setup, ordonné avant le bouncer tout en bas.
          config.api.server.online_client.credentials_path = capiCredentials;

          acquisitions = [
            {
              filenames = [ "/var/log/traefik/access.log" ];
              labels.type = "traefik";
            }
            # le module remplace la liste par défaut (sshd) : on le remet
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=sshd.service" ];
              labels.type = "syslog";
            }
          ];
        };

        readOnlyPaths = [ "/var/log/traefik" ];
        extraGroups = [ "traefik" ];
      };

      services.crowdsec-firewall-bouncer.enable = true;

      # `crowdsec-setup` crée les credentials CAPI (cscli capi register) mais le
      # module ne l'ordonne pas avant l'unité qui enregistre le bouncer : sur un
      # switch, `cscli bouncers list` peut partir avant et échouer.
      systemd.services.crowdsec-firewall-bouncer-register.after = [ "crowdsec-setup.service" ];
    };
}
