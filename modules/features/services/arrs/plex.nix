{
  flake.nixosModules.plex = { ... }: {
    services.plex = {
      enable = true;
      openFirewall = true;
    };

    # lecture seule des bibliothèques gérées par les arrs
    users.users.plex.extraGroups = [ "media" ];
  };
}
