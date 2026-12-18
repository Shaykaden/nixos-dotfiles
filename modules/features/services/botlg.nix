# Bot Discord loup-garou (/home/phos/dev/botlg), service utilisateur.
{
  flake.homeModules.botlg = { identity, pkgs, ... }: {
    systemd.user.services.botlg = {
      Unit = {
        Description = "Bot Discord loup-garou";
        Wants = [ "network-online.target" ];
        After = [ "network-online.target" ];
      };

      Service = {
        WorkingDirectory = "${identity.home}/dev/botlg";
        ExecStart = "${pkgs.nodejs}/bin/node src/index.js";
        Restart = "always";
        RestartSec = 5;
      };

      Install.WantedBy = [ "default.target" ];
    };
  };
}
