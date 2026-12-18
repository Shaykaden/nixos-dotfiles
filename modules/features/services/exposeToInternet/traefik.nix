# Reverse proxy Traefik + certificats Porkbun (DNS-01 natif) + LanguageTool.
#
# LanguageTool n'a aucune authentification : le premier segment du chemin fait
# office de token (`https://languagetool.<domaine>/<token>/v2/check`), parce que
# l'add-on navigateur ne sait envoyer aucun en-tête. Le token vient de sops et
# la config dynamique est rendue à l'exécution (cf. `templates.traefik-dynamic`
# plus bas) : le fichier du store ne contient que le placeholder.
#
# Chaque service exposé se décrit dans `exposed` (sous-domaine, middlewares,
# upstream) : le routeur (règle `Host()`, entryPoint, certResolver) et le
# loadBalancer sont générés à partir de cette table.
#
# Deux façons d'exposer un service, au choix dans `exposed` :
#   - sans `middlewares` : joignable depuis Internet (la route arrive par le
#     forward 443 de la box, rien ne filtre) ;
#   - avec `middlewares = [ "lan-only" ]` : joignable depuis le réseau local
#     seulement, un client extérieur reçoit un 403.
#
# La distinction se joue dans Traefik et pas dans le DNS : chaque sous-domaine
# a son propre CNAME vers l'IP publique (pas de wildcard `*.boshi.moe`). Depuis
# la LAN, le hairpin NAT de la Livebox ramène sur la machine en gardant la
# source (192.168.1.0/24), donc `lan-only` laisse passer. Le certificat est émis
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

      # Une entrée par service exposé : middlewares, upstream, et sous-domaine
      # seulement s'il diffère du nom de l'entrée. Le routeur (règle `Host()`,
      # entryPoint, certResolver, service) et le loadBalancer en sont déduits ;
      # `rule` ne sert qu'aux cas particuliers (LanguageTool).
      exposed = {
        # LanguageTool n'a aucune authentification : le token du premier segment
        # de chemin est retiré AVANT `crowdsec`, pour que l'AppSec voie /v2/...
        # et applique son `exclude-api` (cf. en-tête du fichier).
        languagetool = {
          middlewares = [ "languagetool-strip" ];
          rule = "Host(`languagetool.${identity.domain}`) && (PathPrefix(`/__LT_TOKEN__`) || PathPrefix(`/crowdsec-internal`))";
          upstream = "http://127.0.0.1:${toString config.services.languagetool.port}";
        };

        beszel = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.services.beszel.hub.host}:${toString config.services.beszel.hub.port}";
        };

        # Control plane : joignable sans VPN (enrôlement, DERP sur le même host).
        headscale = {
          upstream = "http://${config.services.headscale.address}:${toString config.services.headscale.port}";
        };

        headplane = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.services.headplane.settings.server.host}:${toString config.services.headplane.settings.server.port}";
        };

        tinyauth = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.services.tinyauth.settings.SERVER_ADDRESS}:${toString config.services.tinyauth.settings.SERVER_PORT}";
        };

        ## OIDC natif sur Tinyauth, donc pas de forward-auth.
        radarr = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.nixflix.radarr.connectionAddress}:${toString config.nixflix.radarr.config.hostConfig.port}";
        };

        sonarr = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.nixflix.sonarr.connectionAddress}:${toString config.nixflix.sonarr.config.hostConfig.port}";
        };

        ## SSO natif via le plugin Jellyfin, donc pas de forward-auth
        jellyfin = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.nixflix.jellyfin.connectionAddress}:${toString config.nixflix.jellyfin.network.internalHttpPort}";
        };

        ## auth plex.tv, donc pas de forward-auth
        plex = {
          middlewares = [ "lan-only" ];
          upstream = "http://127.0.0.1:32400";
        };

        profilarr = {
          middlewares = [ "lan-only" ];
          upstream = "http://127.0.0.1:${toString config.services.profilarr.port}";
        };

        prowlarr = {
          middlewares = [
            "lan-only"
            "tinyauth"
          ];
          upstream = "http://${config.nixflix.prowlarr.connectionAddress}:${toString config.nixflix.prowlarr.config.hostConfig.port}";
        };

        qbittorrent = {
          subdomain = "qbit";
          middlewares = [
            "lan-only"
          ];
          upstream = "http://${config.nixflix.torrentClients.qbittorrent.connectionAddress}:${toString config.nixflix.torrentClients.qbittorrent.webuiPort}";
        };

        qui = {
          middlewares = [ "lan-only" ];
          upstream = "http://${config.services.qui.settings.host}:${toString config.services.qui.settings.port}";
        };

        ## OIDC natif sur Tinyauth, donc pas de forward-auth.
        tracearr = {
          middlewares = [ "lan-only" ];
          upstream = "http://127.0.0.1:${toString config.services.tracearr.port}";
        };

        ## Auth propre à Seerr : ouvert sur Internet, filtre CrowdSec seul.
        seerr = {
          middlewares = [ "crowdsec" ];
          upstream = "http://${config.nixflix.seerr.connectionAddress}:${toString config.nixflix.seerr.port}";
        };
      };

      mkRouter = name: entry: {
        rule = entry.rule or "Host(`${entry.subdomain or name}.${identity.domain}`)";
        entryPoints = [ "https" ];
        service = name;
        middlewares = entry.middlewares or [ ];
        tls.certResolver = "porkbun";
      };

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
              # Le résolveur Tailscale de l'hôte répond NOTIMP aux requêtes SOA
              # des noms de `extra_records` (beszel, tinyauth, headplane…) :
              # sans résolveur public, lego ne trouve pas la zone.
              resolvers = [
                "1.1.1.1:53"
                "1.0.0.1:53"
              ];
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
          # Routeurs et loadBalancers générés depuis `exposed` (ci-dessus).
          routers = lib.mapAttrs mkRouter exposed;
          services = lib.mapAttrs (_: entry: {
            loadBalancer.servers = [ { url = entry.upstream; } ];
          }) exposed;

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

          # À poser dans `exposed` sur les services sans OIDC (Prowlarr,
          # qBittorrent, ...) : middlewares = [ "lan-only" "tinyauth" ];
          middlewares.tinyauth.forwardAuth.address = "http://127.0.0.1:3000/api/auth/traefik";

          middlewares."lan-only".ipAllowList.sourceRange = identity.lan.allowList;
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
        age.keyFile = identity.sopsAgeKey;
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
