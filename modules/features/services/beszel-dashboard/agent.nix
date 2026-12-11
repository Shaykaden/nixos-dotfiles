# Beszel : agent système, socle commun aux rôles `pc` et `nas`.
# LISTEN, SERVICE_PATTERNS et socket podman sont posés par le rôle ou par la feature du conteneur.
{
  flake.nixosModules.beszel-agent =
    { config, lib, ... }:
    {
      services.beszel.agent = {
        enable = true;
        environmentFile = config.sops.secrets."beszel-agent-env".path;
        smartmon.enable = true;
      };

      sops = {
        age.keyFile = lib.mkDefault "/home/phos/.config/sops/age/keys.txt";
        defaultSopsFile = lib.mkDefault ../../../../secrets.yaml;

        # KEY=ssh-ed25519 … fournie par le hub (Add System).
        secrets."beszel-agent-env" = {
          owner = "root";
          group = "beszel-agent";
          mode = "0640";
          restartUnits = [ "beszel-agent.service" ];
        };
      };
    };
}
