# CrowdSec : lit l'access log JSON de Traefik, bannit en L3 via le bouncer firewall.
{
  flake.nixosModules.crowdsec = {
    services.crowdsec = {
      enable = true;
      autoUpdateService = true;
      hub.collections = [ "crowdsecurity/traefik" ];

      settings.acquisitions = [
        {
          filenames = [ "/var/log/traefik/access.log" ];
          labels.type = "traefik"; # -> evt.Parsed.program
        }
        # le module remplace la liste par défaut (sshd) : on le remet
        {
          source = "journalctl";
          journalctl_filter = [ "_SYSTEMD_UNIT=sshd.service" ];
          labels.type = "syslog";
        }
      ];

      readOnlyPaths = [ "/var/log/traefik" ];
      extraGroups = [ "traefik" ];

      # sans quoi le NAT hairpin du LAN se bannit lui-même
      settings.parsers.s02Enrich = [
        {
          name = "lan/whitelist";
          description = "Ne jamais bannir le LAN ni le loopback";
          whitelist = {
            reason = "LAN + loopback";
            ip = [
              "127.0.0.1"
              "::1"
              "192.168.1.0/24"
              "2001:861:3a06:2be0::/64"
            ];
          };
        }
      ];
    };

    services.crowdsec-firewall-bouncer.enable = true;
  };
}
