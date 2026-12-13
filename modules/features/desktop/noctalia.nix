{
  inputs,
  ...
}:
{
  flake.homeModules.noctalia = {
    imports = [ inputs.noctalia.homeModules.default ];

    programs.noctalia = {
      enable = true;
    };
  };

  flake.nixosModules.noctalia = { pkgs, identity, ... }: {
    nix.settings = {
      extra-substituters = [ "https://noctalia.cachix.org" ];
      extra-trusted-public-keys = [
        "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      ];
    };

    services.displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        cursor.size = 24;
        # Même clavier qu'en session : US, AZERTY, bascule Alt+Shift
        keyboard = {
          layout = "us,fr";
          options = "grp:alt_shift_toggle";
        };
      };
      cursorTheme = {
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Ice";
      };
    };

    security.polkit = {
      enable = true;
      extraConfig = ''
        polkit.addRule(function(action, subject) {
          var allowedUsers = ["${identity.username}"];

          if (action.id == "org.noctalia.greeter.sync-appearance" &&
              action.lookup("program") == "${pkgs.noctalia-greeter}/bin/noctalia-greeter-apply-appearance" &&
              action.lookup("user") == "root" &&
              subject.local && subject.active &&
              allowedUsers.indexOf(subject.user) >= 0) {
            return polkit.Result.YES;
          }
        });
      '';
    };
  };
}
