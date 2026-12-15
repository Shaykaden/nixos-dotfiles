{ modulesPath, self, ... }:
{
  imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-graphical-calamares-gnome.nix" ];

  nixpkgs.hostPlatform = "x86_64-linux";

  environment.etc."dotfiles".source = self.outPath;

  # Sans ça l'installation depuis Calamares échoue : la réglette NIX_PATH de
  # l'ISO pointe `flake:nixpkgs` et nixos-install refuse d'évaluer une flake
  # tant que l'ISO ne l'a pas activée (nixpkgs #292465, #322473).
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  isoImage = {
    edition = "GemOS";
    configurationName = "GemOS";
  };
}
