# Control plane Headscale : DERP embarqué comme seul relais, aucun appel vers
# Tailscale Inc. (derp.urls vidé, logtail et checks de version coupés).
{
  flake.nixosModules.headscale =
    { identity, ... }:
    let
      # IP tailnet de l'hôte : premier nœud enrôlé (allocation séquentielle).
      tailnetIp = "100.64.0.1";

      # Même liste que `exposed` dans traefik.nix (sauf languagetool, déjà
      # public) : les appareils enrôlés résolvent le nom vers le tailnet,
      # les autres gardent l'IP publique.
      services = [
        "beszel"
        "headplane"
        "jellyfin"
        "plex"
        "profilarr"
        "prowlarr"
        "qbit"
        "qui"
        "radarr"
        "sonarr"
        "tinyauth"
        "tracearr"
      ];

      # Tailscale SSH : tout appareil du tailnet de l'utilisateur peut se
      # connecter sur ses propres appareils, en root ou non-root. Sans
      # `acls`/`grants`, Headscale laisse tout le trafic passer comme avant.
      policy = builtins.toFile "headscale-policy.hujson" (
        builtins.toJSON {
          ssh = [
            {
              action = "accept";
              src = [ "autogroup:member" ];
              dst = [ "autogroup:self" ];
              users = [
                "autogroup:nonroot"
                "root"
              ];
            }
          ];
        }
      );
    in
    {
      services.headscale = {
        enable = true;
        # 8080 est déjà pris par la LAPI CrowdSec (cf. crowdsec.nix).
        port = 8085;
        settings = {
          server_url = "https://headscale.${identity.domain}";

          # Derrière Traefik : les IP clientes réelles arrivent en X-Forwarded-For.
          trusted_proxies = [
            "127.0.0.1/32"
            "::1/128"
          ];

          # Le module coupe déjà le check de version de Headscale
          # (disable_check_updates) ; auto-update client désactivé côté tailnet.
          auto_update.enabled = false;

          # Les nœuds ne doivent pas téléverser leurs logs chez Tailscale.
          logtail.enabled = false;

          taildrop.enabled = false;

          policy.path = policy;

          # Split-horizon : boshi.moe résolu vers le tailnet pour les appareils
          # enrôlés seulement. nixpkgs impose un résolveur global dès que
          # override_local_dns est vrai. Quad9 est hors d'usage en France
          # (REFUSED / 403 depuis la décision de justice) : Cloudflare, non filtré.
          dns = {
            magic_dns = true;
            base_domain = "tailnet.${identity.domain}";
            override_local_dns = true;
            nameservers.global = [
              "1.1.1.1"
              "1.0.0.1"
            ];
            extra_records = map (subdomain: {
              name = "${subdomain}.${identity.domain}";
              type = "A";
              value = tailnetIp;
            }) services;
          };

          # DERP embarqué : relais et STUN restent sur la machine. STUN est en
          # udp/3478, à forwarder sur la box comme le 443.
          derp = {
            urls = [ ];
            auto_update_enabled = false;
            server = {
              enabled = true;
              region_id = 900;
              region_code = "boshi";
              region_name = "boshi";
              stun_listen_addr = "0.0.0.0:3478";
            };
          };
        };
      };

      networking.firewall.allowedUDPPorts = [ 3478 ];
    };
}
