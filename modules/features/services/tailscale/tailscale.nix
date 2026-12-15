# Client Tailscale de l'hôte, rattaché au Headscale local.
{
  flake.nixosModules.tailscale =
    { identity, ... }:
    {
      services.tailscale = {
        enable = true;
        openFirewall = true;

        # Aucun log vers log.tailscale.com (même si Headscale dit déjà non).
        disableUpstreamLogging = true;

        # `--login-server` n'est passé que si authKeyFile est défini : le
        # premier enrôlement se fait à la main (cf. readme.md).
        extraUpFlags = [ "--login-server=https://headscale.${identity.domain}" ];

        # Serveur Tailscale SSH (policy dans policy.hujson côté Headscale).
        extraSetFlags = [ "--ssh" ];
      };
    };
}
