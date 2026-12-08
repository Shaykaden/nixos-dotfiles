{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  systems = [ "x86_64-linux" ];

  # tack retire les inputs de `flake.nix`, donc `self.inputs` est vide et
  # flake-parts ne peut pas en déduire `pkgs` pour les modules perSystem
  # (formatter, checks.treefmt). On le fournit depuis le pin nixpkgs.
  perSystem =
    { system, ... }:
    {
      _module.args.pkgs = import inputs.nixpkgs { inherit system; };
    };
}
