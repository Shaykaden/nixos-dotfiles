# Valeurs partagées par tous les modules (NixOS et home-manager).
let
  domain = "boshi.moe";
  username = "phos";
  home = "/home/${username}";
in
{
  inherit domain username home;
  email = "boshi@${domain}";
  acmeEmail = "porkbun.phoenix034@passmail.net";
  dotfiles = "${home}/dotfiles";
}
