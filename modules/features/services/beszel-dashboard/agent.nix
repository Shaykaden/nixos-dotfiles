# Beszel : agent système, socle commun aux rôles `pc` et `nas`.
# LISTEN, SERVICE_PATTERNS et le socket podman sont posés par le rôle.
{
  flake.nixosModules.beszel-agent =
    {
      config,
      identity,
      lib,
      ...
    }:
    {
      services.beszel.agent = {
        enable = true;
        environmentFile = config.sops.secrets."beszel-agent-env".path;
        smartmon.enable = true;
      };

      sops = {
        age.keyFile = lib.mkDefault identity.sopsAgeKey;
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
