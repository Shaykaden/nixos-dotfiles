{ modulesPath, self, ... }:
{
  imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];

  nixpkgs.hostPlatform = "x86_64-linux";

  environment.etc."dotfiles".source = self.outPath;

  isoImage = {
    edition = "GemOS";
    configurationName = "GemOS";
  };
}
