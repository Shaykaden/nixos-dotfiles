{
  flake.homeModules.zsh = { pkgs, identity, ... }: {
    programs.zsh = {
      enable = true;

      autosuggestion.enable = true;
      enableCompletion = true;

      shellAliases = {
        "update" = "cd ${identity.dotfiles} && tack update";
        "rebuild" = "nh os switch";
        "hrebuild" = "nh home switch";
        "nix-run" = "nix run nixpkgs#";
        "nix-shell" = "nix-shell --command zsh -p";
        "nix shell" = "nix shell --command zsh";
        "ndev" = "nix develop --command zsh;";

        "ls" = "eza --icons --sort=type --tree --level=1";
        "l" = "eza --icons --sort=type -G";
        "ll" = "eza --icons --sort=type -alh";
        "tree" = "eza --icons --sort=type --tree";

        "bat" = "bat --theme base16";
        "oproject" = "cd $HOME/repos/ ; nvim $(fzf)";
        "edit" = "nvim $(fzf -e)";
      };

      plugins = [
        {
          name = "fzf-tab";
          src = pkgs.fetchFromGitHub {
            owner = "Aloxaf";
            repo = "fzf-tab";
            rev = "master";
            sha256 = "1b4pksrc573aklk71dn2zikiymsvq19bgvamrdffpf7azpq6kxl2";
          };
        }
      ];

      initContent = ''eval "$(devenv hook zsh)"''; # Devenv autoactivation

      # for tack
      completionInit = ''
        fpath=(~/.zfunc $fpath)
        autoload -Uz compinit && compinit
      '';
    };
  };
}
