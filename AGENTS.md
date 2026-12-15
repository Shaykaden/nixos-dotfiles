# dotfiles — NixOS déclaratif (flake-parts + import-tree)

Flake NixOS multi-hôte (`nixosConfigurations.phos`, `nixosConfigurations.kongou`) piloté par `flake-parts` et `import-tree` : **tout fichier `.nix` sous `modules/` est importé automatiquement** comme module flake-parts. `flake.nix` ne fait que brancher les pins tack sur `mkFlake`, `modules/parts.nix` les réglages du flake (systems, flakeModule home-manager).

Hôte `phos` (poste de travail : utilisateur `phos`, home `/home/phos`, hostname `nixos`) et hôte `kongou` (NAS headless : utilisateur `kongou`, home `/home/kongou`, hostname `kongou`, profil `nas`), `stateVersion` `26.05`, nixpkgs `nixos-unstable`, home-manager intégré comme module NixOS. Un seul utilisateur home-manager par hôte, couplé à l'hôte (pas de couche `users/`/`homes/` séparée : choix assumé).

L'identité est **portée par l'hôte** (`modules/hosts/<h>/_identity.nix`), la logique est partagée (`modules/lib/_identity.nix` importée avec les valeurs de l'hôte, qui en dérive `home`, `dotfiles`, `sopsAgeKey`, `sopsFile` et complète `lan.allowList`). Aucune valeur d'hôte ne doit rester en dur dans `modules/features/`.

Les inputs ne sont **pas** déclarés dans `flake.nix` : `tack` (voir `.tack/`) les porte.
`flake.nix` fait `import ./.tack`, `.tack/pins.toml` déclare les pins, `.tack/pins.lock.json`
fixe les révisions, `tack update` met à jour. `flake.lock` reste vide (`{"nodes":{"root":{}}}`) :
c'est normal, inutile de le régénérer.

## Deux axes, à ne pas mélanger

- **`modules/features/<catégorie>/`** — *quoi* : une catégorie = un domaine technique (`cli`, `system`, `desktop`, `applications`, `dev`, `gaming`, `ai`). Un fichier = une feature, qui déclare `flake.nixosModules.<nom>` et/ou `flake.homeModules.<nom>`. Le `default.nix` de la catégorie agrège ses features et expose `flake.<class>Modules.<catégorie>`.
- **`modules/profiles/`** — *pour quelle machine* : `base` (socle headless : `cli` + `system`, réutilisable pour un serveur/NAS) et `workstation` (`base` + `desktop` + `applications` + `dev` + `gaming` + `ai`). L'hôte n'importe **qu'un profil**.

Une feature n'est jamais importée directement par un profil ni par l'hôte : elle passe par le `default.nix` de sa catégorie.

## Anatomie

```
flake.nix                 inputs uniquement (sortie = import-tree ./modules)
modules/
  parts.nix               systems + flakeModule home-manager
  treefmt.nix             nixfmt + check `checks.<system>.treefmt`
  features/
    <cat>/default.nix     agrégat de la catégorie (nixosModules.<cat> / homeModules.<cat>)
    <cat>/<feature>.nix   une feature : flake.nixosModules.<feature> / flake.homeModules.<feature>
  profiles/<classe>.nix   bundle de catégories, imports uniquement
  lib/_identity.nix       logique d'identité (dérivés, valeurs par défaut), importée par chaque hôte
  hosts/phos/
    default.nix           `nixosConfigurations.phos` = phosConfiguration + modules des inputs
    configuration.nix     réglages de la machine : hostName, stateVersion, imports, binding home-manager
    _identity.nix         valeurs propres à l'hôte (domain, email, username, hostName, lan, containers)
    _hardware.nix         spécificités matérielles (amdgpu, kernel cachyos, zram) — module NixOS simple
    _niri-home.nix        réglages d'écran de l'hôte (DP-1) — module home-manager simple
    hardware-configuration.nix  généré par nixos-generate-config, ne pas éditer
  hosts/kongou/
    default.nix           `nixosConfigurations.kongou` = kongouConfiguration + modules des inputs
    configuration.nix     réglages de la machine : hostName, stateVersion, imports, binding home-manager
    _identity.nix         valeurs propres à l'hôte (username `kongou`, hostName `kongou`, …)
    _hardware.nix         spécificités matérielles du NAS (vide tant que la machine n'est pas là)
    hardware-configuration.nix  à générer sur le NAS par nixos-generate-config (n'existe pas encore)
```

## Commandes

Vérifier que le flake évalue (le seul « test » local) — sur l'arbre de travail, donc en voyant les fichiers non suivis :

```sh
nix eval --raw "path:$PWD#nixosConfigurations.phos.config.system.build.toplevel.drvPath"
```

Formatage (réécrit le dépôt) et son check :

```sh
nix fmt
nix build --no-link ".#checks.x86_64-linux.treefmt"
```

Le check treefmt se construit **sans** `path:` : sa dérivation copie la source puis fait
`git init`/`git commit` dedans, et un URL `path:` embarque le vrai `.git`, ce qui rend ce commit
vide et fait échouer le build. `nix fmt` travaille lui sur l'arbre de travail, fichiers non suivis
compris.

Appliquer (effet de bord : uniquement si l'utilisateur le demande, nécessite sudo) :

```sh
nh os switch      # système complet ; programs.nh.flake = /home/phos/dotfiles
nh home switch    # home-manager seul
tack update       # mise à jour des pins (réécrit .tack/pins.lock.json)
tack look         # dérive amont sans toucher au lock
```

## Conventions

- **Un fichier de feature = un nom de sortie**, unique dans `flake.nixosModules` **et** `flake.homeModules`. Ces deux espaces sont plats : deux fichiers qui déclarent le même nom fusionnent **silencieusement** (ancien bug : `homeModules.base` défini à la fois par `applications/base.nix` et `cli/base.nix`, qui dupliquait `localsend` dans `home.packages`).
- **Pas de wrapper inutile.** Un fichier qui n'utilise aucun argument flake-parts (`self`, `inputs`, `lib`…) est un attrset nu, pas une fonction : `{` … `}` et non `{ ... }: {` … `}`. De même pour la valeur d'un module : `flake.homeModules.x = { ... };` (avec ses options directement dedans) et non `= { ... }: { ... };`. On ne garde l'en-tête `{ args }: {` que si le corps en a besoin.
- **Une catégorie n'importe que les fichiers de son propre dossier.** Une feature de `system/` importée par `desktop/default.nix` est une incohérence : déplacer le fichier.
- **Chaque feature est importée par le `default.nix` de son dossier** — sinon c'est du code mort.
- **Un profil ne contient que des imports** (au plus des `lib.mkDefault`). Jamais de `home.packages` ni de configuration concrète : sinon on ne sait plus qui a posé une valeur.
- Noms : une catégorie et un profil ne se recouvrent pas ; pas de suffixe `-profile` (le dossier porte déjà le rôle) ; jamais de nom d'hôte dans `profiles/`.
- **Ajouter une feature** : `features/<cat>/<nom>.nix` avec `flake.<class>Modules.<nom>`, puis l'ajouter au `default.nix` de sa catégorie.
- **Ajouter une catégorie** : `features/<cat>/default.nix`, puis l'ajouter au(x) profil(s) concerné(s).
- **Ajouter une machine** : `hosts/<h>/` (configuration + `_hardware.nix` + `_identity.nix`), une entrée `nixosConfigurations.<h>` sur le modèle de `hosts/phos/default.nix`, et un profil si aucune classe existante ne convient. `system` et `cli` sont déjà réutilisables pour un serveur/NAS.
- Paquets : `home.packages = with pkgs; [ ... ]` dans le module home, `environment.systemPackages` seulement dans une catégorie ou `configuration.nix` pour le strict minimum système.
- Commentaires en français ; `TODO :`/`FIXME :` en fin de ligne pour les points ouverts.
- Commits : Conventional Commits **en anglais**, une ligne, **scope obligatoire** — `refactor(profiles): …`, `feat(checks): …`, `fix(desktop): …`. **Ne jamais committer à la place de l'utilisateur.**
- Jamais d'installation impérative (`nix profile add`, `nix-env -i`) : tout passe par les modules ; pour tester un paquet, `nix run`/`nix build` sans `-o`.

## Pièges

- **`import-tree` importe *tous* les `.nix` de `modules/`** : une erreur de syntaxe n'importe où casse l'évaluation du flake entier, et un fichier qui n'est pas un module flake-parts la casse aussi. Un fichier destiné à être importé par chemin (module NixOS/home « nu », lib d'identité) doit commencer par `_` (`_hardware.nix`, `_niri-home.nix`, `_identity.nix`), sinon il est pris pour un module flake-parts.
- **L'arbre git masque les fichiers non suivis.** `nix eval .#…`, `nix build .#checks…` et `nix flake show` sur un flake `git+file://` ne voient que les fichiers suivis : un fichier nouvellement créé est invisible, et une erreur de nom de module se manifeste par `attribute 'x' missing`. Pendant un refactor, valider avec `path:$PWD#…` (qui voit tout) ; pour comparer à l'état commité, utiliser `git+file:///home/phos/dotfiles?ref=refs/heads/main#…`. Cas particulier : `flake.nix` importe `./.tack`, donc **`.tack/` doit être suivi par git** (`error: Path '.tack' … is not tracked by Git` sinon ; `git add -N .tack` suffit pour évaluer avant commit).
- **Deux `drvPath` différents ne prouvent pas une régression** : l'ordre de `home.packages` change le hash à comportement identique. Comparer les ensembles via `nix eval --json … --apply 'ps: builtins.sort builtins.lessThan (map (p: p.name) ps)'` sur `home.packages`, `environment.systemPackages`, `systemd.services`, `environment.etc`, `boot.kernelModules`.
- **`phosConfiguration` doit rester minimal** : quatre imports côté nixos (`home-manager`, `phosHardware`, le profil, `_hardware.nix`), deux côté home (le profil, `_niri-home.nix`). Toute feature ajoutée là échappe au profil et à la réutilisation.
- `modules/features/ai/secrets/hermes.yaml` est chiffré SOPS (age, clé `~/.config/sops/age/keys.txt`), consommé par `services.hermes-agent.environmentFiles`. Ne jamais y écrire en clair ; passer par `sops`.
- `modules/hosts/phos/hardware-configuration.nix` est généré par `nixos-generate-config` — ne pas l'éditer à la main.
- `secretspec.toml` est un gabarit vide (aucun secret réel) ; `readme.md` est un stub (« installation : »). Ne pas s'appuyer dessus comme documentation.
- Les alias zsh `rebuild`/`hrebuild`/`update` (`features/cli/zsh.nix`) délèguent à `nh os switch` / `nh home switch` / `tack update` sur `/home/phos/dotfiles`.
- **tack 1.0.1, pas la doc upstream.** Le résolveur `.tack/default.nix` est généré par `tack init` : il s'occupe du format `pins.toml`, de la résolution transitive et du `follows`. Ne pas l'éditer à la main ; après une mise à jour de tack, `tack init --resolver` le rafraîchit. Le résolveur installé n'accepte que `{ overrides }` — la doc du dépôt (branche `main`, tack 2.x) passe en plus `flakeInputs`, que cette version refuse, donc s'en tenir à `(import ./.tack) { overrides = args.tackOverrides or { }; }`.
- **flake-parts exige `inputs.self`** : le résolveur ne renvoie que les pins, d'où le `// { inherit self; }` dans `flake.nix`. Le retirer casse `mkFlake` (self introuvable).
- `tack update` relocke **tous** les pins par défaut ; `tack look` montre la dérive sans écrire, `tack update <nom>` limite à un pin, `--accept` accepte la dérive au lieu d'échouer. `tack undo`/`redo` annulent/refont la dernière édition de `pins.toml`.
- `devenv/vs/` est un projet Python/uv indépendant (vapoursynth, package `boshi`), non importé par le flake ; `devenv/` n'est pas un output du dépôt.
- `modules/parts.nix` déclare un seul `systems` (`x86_64-linux`), la seule plateforme utilisée ; ajouter une entrée ici expose `formatter`/`checks` pour cette plateforme.
- L'identité par machine est dans `hosts/<h>/_identity.nix` (valeurs) et `modules/lib/_identity.nix` (logique/dérivés) : dans les features, tout passe par l'argument `identity` (`username`, `home`, `dotfiles`, `sopsAgeKey`, `sopsFile`, `domain`, `email`, `acmeEmail`, `lan.allowList`, `containers`). Il reste du codé-en-dur hors identité (`Europe/Paris`, sortie écran `DP-1`, port `9119` du dashboard hermes, subnet `192.168.15.0/24` de qBittorrent, `tailnetIp` de Headscale).
