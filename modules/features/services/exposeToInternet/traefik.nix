# Reverse proxy Traefik + certificats Porkbun (DNS-01 natif) + LanguageTool.
#
# Deux façons d'exposer un service, au choix sur chaque router :
#   - sans `middlewares` : joignable depuis Internet (la route arrive par le
#     forward 443 de la box, rien ne filtre) ;
#   - avec `middlewares = [ "lan-only" ]` : joignable depuis le réseau local
#     seulement, un client extérieur reçoit un 403.
#
# La distinction se joue dans Traefik et pas dans le DNS : `*.boshi.moe` est un
# wildcard vers l'IP publique, les deux résolvent pareil. Depuis la LAN, le
# hairpin NAT de la Livebox ramène sur la machine en gardant la source
# (192.168.1.0/24), donc `lan-only` laisse passer. Le certificat est émis
# pareil dans les deux cas : DNS-01 ne demande rien à joindre.
#
# Un entryPoint séparé n'est pas possible sur 443 : le listener est déjà en
# wildcard (`*:443`), un bind sur une IP précise du même port échoue.
#
# Certificats : Traefik embarque lego en interne, donc `dnsChallenge` avec
# `provider = "porkbun"` suffit. Traefik émet, stocke dans acme.json et
# renouvelle seul (30 jours avant expiration). Aucun script, aucun timer.
# Les identifiants viennent de PORKBUN_API_KEY / PORKBUN_SECRET_API_KEY
# (noms imposés par lego, lus dans l'environnement du service).
{
  flake.nixosModules.traefik =
    { config, ... }:
    let
      # ── À PERSONNALISER ────────────────────────────────────────────────────
      domain = "boshi.moe"; # ton domaine Porkbun
      acmeEmail = "porkbun.phoenix034@passmail.net"; # contact Let's Encrypt
      # ───────────────────────────────────────────────────────────────────────
    in
    {
      services.traefik = {
        enable = true;

        # Fichier d'environnement (lignes `CLE=valeur`) : le module le pose en
        # EnvironmentFile du service, rendant PORKBUN_* visible du binaire.
        environmentFiles = [ config.sops.secrets."traefik-env".path ];

        staticConfigOptions = {
          log.level = "INFO";

          # lu par crowdsec
          accessLog = {
            filePath = "/var/log/traefik/access.log";
            format = "json";
            # for crowdsec
            fields.headers.names.User-Agent = "keep";
          };

          entryPoints = {
            http = {
              address = ":80";
              http.redirections.entryPoint = {
                to = "https";
                scheme = "https";
                permanent = true;
              };
            };

            https = {
              address = ":443";
              asDefault = true;
            };
          };

          # Émission / renouvellement automatiques, via le lego embarqué.
          certificatesResolvers.porkbun.acme = {
            email = acmeEmail;
            # Persisté dans dataDir (= /var/lib/traefik), déjà en 0700 traefik.
            storage = "${config.services.traefik.dataDir}/acme.json";
            keyType = "EC256";

            dnsChallenge = {
              provider = "porkbun";
              # Attend que le TXT soit propagé chez l'autorité avant de rendre la
              # main à Let's Encrypt. En 3.x le champ est sous `propagation`
              # (`dnsChallenge.delayBeforeChecks` n'existe plus : "field not found").
              propagation.delayBeforeChecks = 15;
            };
          };

          # Plugin communautaire chargé (et téléchargé au démarrage depuis
          # plugins.traefik.io) dans /var/lib/traefik/plugins-storage : c'est lui
          # qui parle à l'AppSec (L7), le bouncer firewall restant en L3.
          experimental.plugins.crowdsec = {
            moduleName = "github.com/maxlerebourg/crowdsec-bouncer-traefik-plugin";
            version = "v1.8.1";
          };

          # `providers.file.filename` volontairement ABSENT : le module le
          # renseigne lui-même avec le chemin de la config dynamique qu'il
          # génère (recursiveUpdate sur staticConfigOptions). Le lire ici donne
          # `null` -> "cannot coerce null to a string".
        };

        dynamicConfigOptions.http = {
          # Public : reçoit le challenge bot (AppSec) mais rien d'autre n'est
          # filtré. Règle par `Host` donc `/crowdsec-internal` est couvert, ce
          # qui est obligatoire pour que le challenge puisse être résolu.
          routers.languagetool = {
            rule = "Host(`languagetool.${domain}`)";
            entryPoints = [ "https" ];
            service = "languagetool";
            middlewares = [ "crowdsec" ];
            # Demande le certificat à ce resolver : c'est lui qui pilote l'ACME.
            tls.certResolver = "porkbun";
          };

          services.languagetool.loadBalancer.servers = [
            { url = "http://127.0.0.1:8081"; } # port publié par le conteneur
          ];

          # LAN uniquement : le hub n'écoute qu'en loopback derrière Traefik.
          routers.beszel = {
            rule = "Host(`beszel.${domain}`)";
            entryPoints = [ "https" ];
            service = "beszel";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.beszel.loadBalancer.servers = [
            { url = "http://127.0.0.1:8090"; }
          ];

          # Bouncer L7 : décisions de la LAPI + requête poussée à l'AppSec
          # (WAF, et le challenge bot). Clé lue dans le secret sops.
          middlewares.crowdsec.plugin.crowdsec = {
            enabled = true;
            crowdsecMode = "live";
            crowdsecLapiHost = "127.0.0.1:8080";
            crowdsecLapiKeyFile = config.sops.secrets."crowdsec-traefik-key".path;
            crowdsecAppsecEnabled = true;
            crowdsecAppsecHost = "127.0.0.1:7422";
          };

          # Ce que `lan-only` accepte. 192.168.1.254 = Livebox, .182 = cette
          # machine. Le /64 v6 est le préfixe délégué par la Livebox : il peut
          # changer au reboot de la box, un client qui arriverait en v6 serait
          # alors refusé (les clients v4 passent par l'IP publique).
          middlewares."lan-only".ipAllowList.sourceRange = [
            "127.0.0.1/32"
            "::1/128"
            "192.168.1.0/24"
            "2001:861:3a06:2be0::/64"
          ];
        };
      };

      # 80 pour la redirection, 443 pour le trafic applicatif. La règle ouvre
      # les deux familles (v4 et v6) ; ce qui est joignable depuis Internet
      # dépend ensuite du forward de la box et du wildcard DNS (aucun AAAA
      # aujourd'hui).
      networking.firewall.allowedTCPPorts = [
        80
        443
      ];

      # dossier de l'access log, créé et chown par systemd (0750 traefik:traefik)
      systemd.services.traefik.serviceConfig = {
        LogsDirectory = "traefik";
        LogsDirectoryMode = "0750";
      };

      # Traefik ne rotate jamais son access log (et ne le rouvre pas sur signal)
      services.logrotate.settings.traefik-access = {
        files = "/var/log/traefik/*.log";
        size = "20M";
        rotate = 5;
        compress = true;
        missingok = true;
        notifempty = true;
        copytruncate = true;
      };

      # Aucune dépendance d'unité vers sops à déclarer ici, et surtout PAS
      # `requires = [ "sops-install-secrets.service" ]` :
      #   - par défaut (`sops.useSystemdActivation = false`, soit ni sysusers ni
      #     userborn) cette unité n'existe pas du tout ; les secrets sont posés
      #     par le script d'activation `setupSecrets` pendant le switch, donc
      #     avant que systemd ne démarre la moindre unité ;
      #   - en mode systemd, sops-install-secrets est `Before=sysinit.target` et
      #     traefik.service garde ses DefaultDependencies, donc il est déjà
      #     `After=sysinit.target` : l'ordre est garanti sans rien écrire.
      # Un `requires` vers une unité absente fait échouer la transaction de
      # démarrage ("Failed to create traefik.service/start: Unit
      # sops-install-secrets.service not found"), ce qui laisse le service
      # `inactive` en silence après un switch. Même chose côté nixpkgs : le seul
      # module qui référence cette unité (netbird) la met dans une liste
      # optionnelle vide par défaut.
      #
      # Si la clé Porkbun tourne et qu'on veut que traefik reparte avec la
      # nouvelle valeur, le levier prévu est `restartUnits` (ci-dessous), pas une
      # dépendance d'ordonnancement.

      sops = {
        # Clé age de déchiffrement, hors du dépôt (jamais commitée).
        age.keyFile = "/home/phos/.config/sops/age/keys.txt";
        defaultSopsFile = ../../../../secrets.yaml;

        # Lignes `CLE=valeur` attendues par traefik (EnvironmentFile + lego) :
        #   PORKBUN_API_KEY=…
        #   PORKBUN_SECRET_API_KEY=…
        # `lego` lit ces deux noms EXACTEMENT : toute faute (ex. SECRECT) donne
        # un 401 opaque au moment du challenge DNS.
        secrets."traefik-env" = {
          owner = "root";
          group = "traefik";
          mode = "0640";
          # Mécanisme officiel de sops-nix : quand la valeur change, traefik est
          # redémarré pour relire ses PORKBUN_* (sinon il garde les anciennes).
          restartUnits = [ "traefik.service" ];
        };
      };

    };
}
