{ inputs, ... }: {
  flake.nixosModules.nixflix = {
    imports = [ inputs.nixflix.nixosModules.default ];
  };
}
