# nixos-dotfiles

Configuration NixOS personnelle en pattern **dendritic** : `flake-parts` produit les sorties et
`import-tree` importe automatiquement tout fichier `.nix` sous `modules/`, sans liste d'imports à
maintenir. Home-manager est branché comme module NixOS. Un seul hôte : `phos` (hostname `nixos`,
`stateVersion` 26.05), sur `nixpkgs` `nixos-unstable`, avec niri et noctalia.

## Structure

```
.
├── flake.nix
├── flake.lock
└── modules/
    ├── parts.nix
    ├── treefmt.nix
    ├── features/
    │   ├── ai/
    │   ├── applications/
    │   ├── cli/
    │   ├── desktop/
    │   ├── dev/
    │   ├── gaming/
    │   ├── services/
    │   └── system/
    ├── profiles/
    │   ├── base.nix
    │   └── workstation.nix
    └── hosts/
        └── phos/
            ├── default.nix
            ├── configuration.nix
            ├── _hardware.nix
            ├── _niri-home.nix
            └── hardware-configuration.nix
```

## Commandes

```sh
nh os -q switch . -H phos
```

## Action manuel pour le nas

- Taguer les indexers à la main dans Sonarr et Radarr (_Settings → Indexers_, entrées suffixées
  `(Prowlarr)` → _Tags_) : Prowlarr ne recopie jamais ses tags vers les *arr.
- Qbittorrent -> changer le type de database
- Setup qui
- Setup plex
- Setup Jellyfin : se connecter une fois en SSO (`boshi`) pour créer le compte puis lui ajouter les droits; Quick Connect
  (`https://jellyfin.boshi.moe/sso/OIDC/QuickConnect/tinyauth`) pour les clients TV/mobile.
- Setup Seerr
- Setup Tracearr

## Ajouter une machine à Beszel

Le hub tourne sur `phos`, en LAN only : <https://beszel.boshi.moe>. Dans l'UI, _Add System_ →
Host = IP de la machine visée, port `45876` → copier la KEY.

Sur une autre machine NixOS, l'agent seul suffit. La KEY est la clé publique du hub, elle peut
rester dans `environment` (le store est lisible, mais ce n'est pas un secret) :

```nix
services.beszel.agent = {
  enable = true;
  environment = {
    KEY = "ssh-ed25519 AAAA…";
    LISTEN = "0.0.0.0:45876";
  };
  openFirewall = true;
  smartmon.enable = true;
};
```

Le hub se connecte en SSH sortant vers `<ip>:45876` : rien à rediriger sur la box de la machine
surveillée. `openFirewall` n'ouvre que 45876, le module lisant `environment.PORT` (déprécié) et
non `LISTEN` — un autre port demande d'ouvrir le pare-feu à la main.

Machine hors du LAN, sans port entrant : mode WebSocket, `HUB_URL` + `TOKEN` côté agent (token
universel dans _Settings → Tokens_) et `DISABLE_SSH = true` côté hub. Une machine non-NixOS prend
l'installateur amont ou l'image `henrygd/beszel-agent`, avec les mêmes variables.
