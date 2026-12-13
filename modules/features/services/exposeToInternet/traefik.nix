# Reverse proxy Traefik + certificats Porkbun (DNS-01 natif) + LanguageTool.
#
# LanguageTool n'a aucune authentification : le premier segment du chemin fait
# office de token (`https://languagetool.<domaine>/<token>/v2/check`), parce que
# l'add-on navigateur ne sait envoyer aucun en-tête. Le token vient de sops et
# la config dynamique est rendue à l'exécution (cf. `templates.traefik-dynamic`
# plus bas) : le fichier du store ne contient que le placeholder.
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
    {
      config,
      lib,
      pkgs,
      identity,
      ...
    }:
    let
      # `providers.file.filename` et `directory` sont exclusifs, et le module
      # force `filename` vers son fichier du store : on régénère donc la config
      # statique à l'identique (mêmes options, même writer TOML) en pointant la
      # config dynamique vers le fichier rendu par sops, hors du store.
      staticConfigFile = (pkgs.formats.toml { }).generate "traefik-static.toml" (
        lib.recursiveUpdate config.services.traefik.staticConfigOptions {
          providers.file.filename = "/run/traefik-dynamic/config.yaml";
        }
      );
    in
    {
      services.traefik = {
        enable = true;
        inherit staticConfigFile;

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
            email = identity.acmeEmail;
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
          # `null` -> "cannot coerce null to a string". Ici c'est la config
          # statique régénérée dans le `let` qui porte la valeur (fichier sops).
        };

        dynamicConfigOptions.http = {
          # Public : reçoit le challenge bot (AppSec) mais rien d'autre n'est
          # filtré. Règle par `Host` donc `/crowdsec-internal` est couvert, ce
          # qui est obligatoire pour que le challenge puisse être résolu.
          #
          # Le token occupe le premier segment du chemin (l'add-on navigateur ne
          # sait pas envoyer d'en-tête `Authorization`) : sans lui, le routeur
          # ne matche pas et Traefik renvoie son 404. `languagetool-strip` le
          # retire AVANT `crowdsec` pour que l'AppSec voie `/v2/...` et applique
          # son `exclude-api` (sinon le challenge tombe sur les appels de l'API).
          routers.languagetool = {
            rule = "Host(`languagetool.${identity.domain}`) && (PathPrefix(`/__LT_TOKEN__`) || PathPrefix(`/crowdsec-internal`))";
            entryPoints = [ "https" ];
            service = "languagetool";
            middlewares = [
              "languagetool-strip"
              "crowdsec"
            ];
            # Demande le certificat à ce resolver : c'est lui qui pilote l'ACME.
            tls.certResolver = "porkbun";
          };

          services.languagetool.loadBalancer.servers = [
            { url = "http://127.0.0.1:${toString config.services.languagetool.port}"; }
          ];

          # LAN uniquement : le hub n'écoute qu'en loopback derrière Traefik.
          routers.beszel = {
            rule = "Host(`beszel.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "beszel";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.beszel.loadBalancer.servers = [
            { url = "http://${config.services.beszel.hub.host}:${toString config.services.beszel.hub.port}"; }
          ];

          # SSO : Tinyauth (IdP OIDC des arrs + portail éventuel).
          routers.tinyauth = {
            rule = "Host(`tinyauth.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "tinyauth";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.tinyauth.loadBalancer.servers = [
            {
              url = "http://${config.services.tinyauth.settings.SERVER_ADDRESS}:${toString config.services.tinyauth.settings.SERVER_PORT}";
            }
          ];

          # Radarr : login OIDC natif sur Tinyauth, donc pas de forward-auth.
          routers.radarr = {
            rule = "Host(`radarr.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "radarr";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.radarr.loadBalancer.servers = [
            {
              url = "http://${config.nixflix.radarr.connectionAddress}:${toString config.nixflix.radarr.config.hostConfig.port}";
            }
          ];

          routers.sonarr = {
            rule = "Host(`sonarr.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "sonarr";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.sonarr.loadBalancer.servers = [
            {
              url = "http://${config.nixflix.sonarr.connectionAddress}:${toString config.nixflix.sonarr.config.hostConfig.port}";
            }
          ];

          # Profilarr : login OIDC natif sur Tinyauth, donc pas de forward-auth.
          # La progression des jobs arrive en SSE sur /jobs/events : ne pas lui
          # ajouter de middleware de buffering.
          routers.profilarr = {
            rule = "Host(`profilarr.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "profilarr";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.profilarr.loadBalancer.servers = [
            { url = "http://127.0.0.1:${toString config.services.profilarr.port}"; }
          ];

          # Prowlarr : pas d'OIDC natif, donc forward-auth tinyauth.
          routers.prowlarr = {
            rule = "Host(`prowlarr.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "prowlarr";
            middlewares = [
              "lan-only"
              "tinyauth"
            ];
            tls.certResolver = "porkbun";
          };

          services.prowlarr.loadBalancer.servers = [
            {
              url = "http://${config.nixflix.prowlarr.connectionAddress}:${toString config.nixflix.prowlarr.config.hostConfig.port}";
            }
          ];

          # qBittorrent : pas d'OIDC natif, donc forward-auth tinyauth ; la
          # WebUI authentifie déjà toute connexion venue de la loopback, d'où
          # un seul login. Backend = adresse du namespace WireGuard
          # (192.168.15.1) quand le confinement est actif.
          routers.qbittorrent = {
            rule = "Host(`qbit.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "qbittorrent";
            middlewares = [
              "lan-only"
              "tinyauth"
            ];
            tls.certResolver = "porkbun";
          };

          services.qbittorrent.loadBalancer.servers = [
            {
              url = "http://${config.nixflix.torrentClients.qbittorrent.connectionAddress}:${toString config.nixflix.torrentClients.qbittorrent.webuiPort}";
            }
          ];

          # qui : OIDC natif sur Tinyauth, donc pas de forward-auth.
          routers.qui = {
            rule = "Host(`qui.${identity.domain}`)";
            entryPoints = [ "https" ];
            service = "qui";
            middlewares = [ "lan-only" ];
            tls.certResolver = "porkbun";
          };

          services.qui.loadBalancer.servers = [
            {
              url = "http://${config.services.qui.settings.host}:${toString config.services.qui.settings.port}";
            }
          ];

          middlewares.languagetool-strip.stripPrefix.prefixes = [ "/__LT_TOKEN__" ];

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

          # À poser sur les routers des apps sans OIDC (Prowlarr, Lidarr, ...) :
          # middlewares = [ "lan-only" "tinyauth" ];
          middlewares.tinyauth.forwardAuth.address = "http://127.0.0.1:3000/api/auth/traefik";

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

        # Token du chemin LanguageTool. Seule cette déclaration compte : le
        # fichier /run/secrets/languagetool-token n'est lu par personne, c'est
        # le template ci-dessous qui l'injecte.
        secrets."languagetool-token" = { };

        # Config dynamique rendue à l'exécution : dans le dépôt public, le token
        # ne peut pas être littéral, et Traefik ne sait pas relire un secret.
        # Le fichier du store ne contient donc que le placeholder `<SOPS:…>`,
        # remplacé par sops à l'activation (avant le démarrage des units) ;
        # Traefik le lit au démarrage, `watch` n'est pas nécessaire.
        # `toYAML` de nixpkgs émet du JSON (superset de YAML) : le fichier est
        # valide pour le provider `file`, à qui l'extension `.yaml` suffit.
        templates."traefik-dynamic" = {
          content = lib.replaceStrings [ "__LT_TOKEN__" ] [ config.sops.placeholder."languagetool-token" ] (
            lib.generators.toYAML { } config.services.traefik.dynamicConfigOptions
          );
          path = "/run/traefik-dynamic/config.yaml";
          owner = null; # uid 0
          group = "traefik";
          mode = "0440";
          restartUnits = [ "traefik.service" ];
        };
      };

    };
}
