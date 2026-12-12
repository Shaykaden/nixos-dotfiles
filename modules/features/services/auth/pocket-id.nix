{
  flake.nixosModules.pocket-id =
    { config, ... }:
    {
      services.pocket-id = {
        enable = true;

        credentials.ENCRYPTION_KEY = config.sops.secrets."pocket-id-key".path;

        settings = {
          APP_URL = "https://pocketid.boshi.moe";
          TRUST_PROXY = true;
          HOST = "127.0.0.1";
          PORT = 1411;
          ANALYTICS_DISABLED = true;
        };
      };

      sops.secrets."pocket-id-key" = { };
    };
}
