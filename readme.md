# nixos-dotfiles

Configuration NixOS personnelle en pattern **dendritic** : `flake-parts` produit les sorties et
`import-tree` importe automatiquement tout fichier `.nix` sous `modules/`, sans liste d'imports à
maintenir. Home-manager est branché comme module NixOS. Deux hôtes : `phos` (poste de travail,
hostname `nixos`, `stateVersion` 26.05, sur `nixpkgs` `nixos-unstable`, avec niri et noctalia) et
`kongou` (NAS headless, hostname `kongou`, profil `nas` : base + tailscale/headscale/headplane).
L'identité par machine est dans `modules/hosts/<hôte>/_identity.nix`, la logique commune dans
`modules/lib/_identity.nix`.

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
    ├── lib/
    │   └── _identity.nix
    ├── profiles/
    │   ├── base.nix
    │   └── workstation.nix
    └── hosts/
        ├── phos/
        │   ├── default.nix
        │   ├── configuration.nix
        │   ├── _identity.nix
        │   ├── _hardware.nix
        │   ├── _niri-home.nix
        │   └── hardware-configuration.nix
        └── kongou/
            ├── default.nix
            ├── configuration.nix
            ├── _identity.nix
            └── _hardware.nix
```

## Commandes

```sh
nh os -q switch . -H phos
```

## À faire pour le NAS (kongou)

### Mise en place

- nix --extra-experimental-features "nix-command flakes" <cmd>
- [ ] Générer `modules/hosts/kongou/hardware-configuration.nix` sur la machine, depuis l'ISO où le dépôt est monté sur `/etc/dotfiles` :

      ```sh
      cd /etc/dotfiles/modules/hosts/kongou
      nixos-generate-config --show-hardware-config > hardware-configuration.nix
      ```

      avec l'export `flake.nixosModules.kongouHardware = …` — sans lui, `nixosConfigurations.kongou` ne s'évalue pas
      (`attribute 'kongouHardware' missing`).

- [ ] Compléter `modules/hosts/kongou/_hardware.nix` (pilotes, kernel, swap) — vide pour l'instant.
- [ ] Vérifier `modules/hosts/kongou/_identity.nix` : `email` (identifiant OIDC), `lan.allowList`
      (subnet de la box du NAS, IPv6), `containers` (uid/gid) et `acmeEmail` si le compte ACME change.
- [ ] Ajouter la clé age du NAS dans `secrets.yaml` (recipient) pour que sops puisse déchiffrer sur cette machine.
- [ ] Installer le système : `nh os switch . -H kongou` (depuis la machine, ou `nixos-install`).

### Après démarrage

- [ ] Enrôler le NAS en tant que nœud Headscale (voir la section « Tailscale (Headscale) » :
      utilisateur `kongou`, preauth key, `tailscale up`, `tailscale ip -4` doit donner `100.64.0.1`).
- [ ] Taguer les indexers à la main dans Sonarr et Radarr (_Settings → Indexers_, entrées suffixées
      `(Prowlarr)` → _Tags_) : Prowlarr ne recopie jamais ses tags vers les *arr.
- [ ] Qbittorrent -> changer le type de database
- [ ] Setup qui
- [ ] Setup plex
- [ ] Setup Jellyfin : se connecter une fois en SSO (`boshi`) pour créer le compte puis lui ajouter les droits; Quick Connect
      (`https://jellyfin.boshi.moe/sso/OIDC/QuickConnect/tinyauth`) pour les clients TV/mobile.
- [ ] Setup Seerr
- [ ] Setup Tracearr

## Tailscale (Headscale)

Contrôle `https://headscale.boshi.moe`, UI `https://headplane.boshi.moe/admin` (LAN ou tailnet
seulement ; Headplane vit sous `/admin`, son `base_path` par défaut).
Côté box : forward TCP 443 (déjà là) + **UDP 3478** (STUN du DERP embarqué) et **UDP 41641**
(WireGuard direct) ; créer les enregistrements DNS `headscale` et `headplane` vers l'IP publique.

Premier enrôlement (une fois, à la main) :

```sh
sudo headscale users create phos
sudo headscale users list                        # relever l'ID (1)
sudo headscale preauthkeys create -u 1           # -u attend l'ID, pas le nom
sudo headscale apikeys create                    # à coller dans l'UI Headplane
sudo tailscale up --login-server=https://headscale.boshi.moe --auth-key <clé>
tailscale ip -4                                  # 100.64.0.1 attendu (cf. tailnetIp dans headscale.nix)
```

Téléphone : app Tailscale → _Use an alternate server_ → `https://headscale.boshi.moe`. La page
affichée donne un `auth-id` à valider ici : `sudo headscale auth register --auth-id <id> --user phos`.
DNS Tailscale activé, **aucun exit node**.

SSH : Tailscale SSH (aucun sshd ni clé). Depuis un appareil du tailnet :
`ssh phos@100.64.0.1` ou `ssh root@nixos.tailnet.boshi.moe` (n'importe quel client SSH marche).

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
