# CrowdSec : lit l'access log JSON de Traefik, bannit en L3 via le bouncer
# firewall et inspecte le HTTP en L7 via l'AppSec (WAF + bot challenge).
{
  flake.nixosModules.crowdsec =
    { config, pkgs, ... }:
    let
      capiCredentials = "${config.services.crowdsec.settings.config.config_paths.data_dir}/online_api_credentials.yaml";
      # clé du bouncer L7 (plugin Traefik), valeur fixe pour que les deux côtés la partagent
      traefikKey = config.sops.secrets."crowdsec-traefik-key".path;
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
          # AppSec : règles vpatch-* (CVE) et generic-* + base-config, dont
          # `crowdsecurity/appsec-default` a besoin pour se charger.
          "crowdsecurity/appsec-virtual-patching"
          "crowdsecurity/appsec-generic-rules"
          # bot detection : le challenge PoW/empreinte + ses seuils et exclusions
          "crowdsecurity/appsec-bot-challenge"
          # parser + scénarios brute-force / user-enum des logs Jellyfin
          "LePresidente/jellyfin"
        ];
        # jamais bannir le RFC1918 / loopback (NAT hairpin du modem)
        hub.parsers = [ "crowdsecurity/whitelists" ];
        # hors collection : celui qui agrège vpatch-* / generic-* / challenge
        hub.appsec-configs = [ "crowdsecurity/appsec-default" ];

        settings = {
          # GeoBlocking AppSec : "FR" et "" (IP privées ou inconnues de la base)
          # passent, le reste est rejeté avant les règles WAF.
          appsecConfigs = [
            {
              name = "crowdsecurity/france-only";
              default_remediation = "ban";
              inband.pre_eval = [
                {
                  filter = ''IPToCountry(req.RemoteAddr) not in ["FR", ""]'';
                  apply = [ ''DropRequest("Forbidden Country")'' ];
                }
              ];
            }
          ];

          # blocklist communautaire : `cscli capi register` est joué par
          # crowdsec-setup, ordonné avant le bouncer tout en bas.
          config.api.server.online_client.credentials_path = capiCredentials;

          acquisitions = [
            {
              filenames = [ "/var/log/traefik/access.log" ];
              labels.type = "traefik";
            }
            # échecs d'auth Jellyfin (logDir de nixflix sous stateDir = /var/lib)
            {
              filenames = [ "/var/lib/jellyfin/log/log_*.log" ];
              labels.type = "jellyfin";
            }
            # le module remplace la liste par défaut (sshd) : on le remet
            {
              source = "journalctl";
              journalctl_filter = [ "_SYSTEMD_UNIT=sshd.service" ];
              labels.type = "syslog";
            }
            # AppSec : le plugin Traefik lui pousse chaque requête. Le glob ne
            # charge que les configs installées : scoring (SendChallenge), seuil
            # balanced (rejet >= 75) et les exclusions bots/paths fournies.
            {
              source = "appsec";
              listen_addr = "127.0.0.1:7422";
              appsec_configs = [
                "crowdsecurity/appsec-default"
                "crowdsecurity/appsec-bot-*"
                "crowdsecurity/france-only"
              ];
              labels.type = "appsec";
            }
          ];
        };

        readOnlyPaths = [
          "/var/log/traefik"
          "/var/lib/jellyfin/log"
        ];
        extraGroups = [
          "traefik"
          "media"
        ];
      };

      services.crowdsec-firewall-bouncer.enable = true;

      # `crowdsec-setup` crée les credentials CAPI (cscli capi register) mais le
      # module ne l'ordonne pas avant l'unité qui enregistre le bouncer : sur un
      # switch, `cscli bouncers list` peut partir avant et échouer.
      systemd.services.crowdsec-firewall-bouncer-register.after = [ "crowdsec-setup.service" ];

      # Clé du bouncer L7, lue par le plugin Traefik et enregistrée par l'unité
      # ci-dessous : une valeur fixe pour que les deux côtés se retrouvent.
      sops.secrets."crowdsec-traefik-key" = {
        owner = "root";
        group = "traefik";
        mode = "0440";
        restartUnits = [
          "traefik.service"
          "crowdsec-bouncer-traefik.service"
        ];
      };

      # nixpkgs n'a pas d'option "bouncers" : même pattern que
      # crowdsec-firewall-bouncer-register, en idempotent (réenregistre si la
      # clé enregistrée n'est plus celle du secret).
      systemd.services.crowdsec-bouncer-traefik = {
        description = "Register the Traefik CrowdSec bouncer";
        wantedBy = [ "multi-user.target" ];
        after = [ "crowdsec.service" ];
        wants = [ "crowdsec.service" ];
        before = [ "traefik.service" ];
        path = [
          config.services.crowdsec.package
          pkgs.curl
          pkgs.jq
        ];
        script = ''
          key=$(cat "$CREDENTIALS_DIRECTORY/key")

          if cscli bouncers list --output json | jq -e -- 'any(.[]; .name == "traefik")' > /dev/null; then
            code=$(curl -s -o /dev/null -w '%{http_code}' \
              -H "X-Api-Key: $key" \
              'http://${config.services.crowdsec.settings.config.api.server.listen_uri}/v1/decisions/stream?startup=true')
            [ "$code" = "200" ] && exit 0
            cscli bouncers delete traefik
          fi

          # stdout ne doit pas finir dans le journal : cscli y affiche la clé
          cscli bouncers add --key "$key" traefik > /dev/null
        '';
        serviceConfig = {
          Type = "oneshot";
          User = config.services.crowdsec.user;
          Group = config.services.crowdsec.group;
          DynamicUser = true;
          LoadCredential = "key:${traefikKey}";
          ReadWritePaths = [ "/var/lib/crowdsec" ];
          LockPersonality = true;
          PrivateDevices = true;
          ProcSubset = "pid";
          ProtectClock = true;
          ProtectControlGroups = true;
          ProtectHome = true;
          ProtectHostname = true;
          ProtectKernelLogs = true;
          ProtectKernelModules = true;
          ProtectKernelTunables = true;
          ProtectProc = "invisible";
          RestrictNamespaces = true;
          RestrictRealtime = true;
          SystemCallArchitectures = "native";
          # cscli et curl interrogent la LAPI en HTTP sur 127.0.0.1.
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          CapabilityBoundingSet = [ "" ];
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
          UMask = "0077";
        };
      };
    };
}
