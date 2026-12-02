{
  description = "NixOS configuration for phos";

  # les inputs ne sont pas déclarés ici : tack les porte (./.tack/pins.toml)
  # `tack update` résout les révisions dans ./.tack/pins.lock.json
  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) { overrides = args.tackOverrides or { }; };
    in
    inputs.flake-parts.lib.mkFlake { inherit self inputs; } (inputs.import-tree ./modules);
}
