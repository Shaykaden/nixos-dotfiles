# Reverse proxy Traefik + certificats Porkbun (DNS-01 natif) + LanguageTool.
#
# Pour l'instant : UN seul service exposé (LanguageTool), pas de geoblock, pas
# de CrowdSec, pas d'Authelia. Le squelette (entryPoints, resolver, provider
# fichier) est prévu pour les ajouter sans restructurer.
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

      ltHost = "languagetool.${domain}"; # nom public de LanguageTool
      ltUpstream = "http://127.0.0.1:8081"; # port publié par le conteneur languagetool
    in
    {
      services.traefik = {
        enable = true;

        # Fichier d'environnement (lignes `CLE=valeur`) : le module le pose en
        # EnvironmentFile du service, rendant PORKBUN_* visible du binaire.
        environmentFiles = [ config.sops.secrets."traefik-env".path ];

        staticConfigOptions = {
          log.level = "INFO";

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
              propagation.delayBeforeChecks = 10;
            };
          };

          # `providers.file.filename` volontairement ABSENT : le module le
          # renseigne lui-même avec le chemin de la config dynamique qu'il
          # génère (recursiveUpdate sur staticConfigOptions). Le lire ici donne
          # `null` -> "cannot coerce null to a string".
        };

        dynamicConfigOptions.http = {
          routers.languagetool = {
            rule = "Host(`${ltHost}`)";
            entryPoints = [ "https" ];
            service = "languagetool";
            # Demande le certificat à ce resolver : c'est lui qui pilote l'ACME.
            tls.certResolver = "porkbun";
          };

          services.languagetool.loadBalancer.servers = [
            { url = ltUpstream; }
          ];
        };
      };

      # 80 pour la redirection, 443 pour le trafic applicatif.
      networking.firewall.allowedTCPPorts = [
        80
        443
      ];

      # Les identifiants Porkbun viennent du fichier sops : il doit exister
      # avant le démarrage du service.
      systemd.services.traefik = {
        after = [ "sops-install-secrets.service" ];
        requires = [ "sops-install-secrets.service" ];
      };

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
        };
      };

    };
}
