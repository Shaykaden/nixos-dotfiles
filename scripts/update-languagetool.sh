#!/usr/bin/env bash
# Met à jour l'image LanguageTool du service quadlet : imageTag, imageDigest
# (index multi-arch publié par l'amont) et imageHash (sha256 du tarball produit
# par le skopeo du nixpkgs épinglé — l'outputHash de pullImage en dépend).
#
#   scripts/update-languagetool.sh              # dernière version publiée
#   scripts/update-languagetool.sh --dry-run    # affiche sans rien écrire
#   scripts/update-languagetool.sh --tag 6.9-1  # version imposée
set -euo pipefail

repo=$(git rev-parse --show-toplevel)
cd "$repo"

file=modules/features/services/languagetool.nix
image=docker.io/meyay/languagetool
path=meyay/languagetool

die() {
  echo "$0: $*" >&2
  exit 1
}

dry_run=false
tag=
user_tag=
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) dry_run=true ;;
    --tag) tag=${2:-}; user_tag=$tag; shift ;;
    *) die "usage: $0 [--dry-run] [--tag <version>]" ;;
  esac
  shift
done

current=$(sed -n 's/^  imageTag = "\(.*\)";$/\1/p' "$file")
[ -n "$current" ] || die "imageTag introuvable dans $file"

# Tous les tags publiés, puis ceux qui sont figés au schéma <majeure.mineure>-<build>
# (`latest` et `6.8` sont repointés à chaque build : alias, pas des versions).
raw=$(curl -fsS "https://hub.docker.com/v2/repositories/$path/tags?page_size=100") ||
  die "listing des tags impossible pour $path"
all=$(
  printf '%s\n' "$raw" |
    grep -oE '"name"[[:space:]]*:[[:space:]]*"[^"]*"' |
    sed 's/.*:[[:space:]]*"//; s/"$//' |
    sort -V
)
tags=$(printf '%s\n' "$all" | grep -E '^[0-9]+\.[0-9]+-[0-9]+$')
[ -n "$tags" ] || die "aucun tag <majeure.mineure>-<build> publié pour $path"

# 1. Version : la plus récente figée DANS LA BRANCHE MAJEURE du tag épinglé
#    (`6.8-15` -> majeur 6). Un changement majeur est un breaking change : il se
#    décide à la main, en éditant imageTag, ou en le forçant par --tag.
major=${current%%.*}
branch=$(printf '%s\n' "$tags" | grep -E "^${major}\.[0-9]+-[0-9]+$" || true)
newest=$(printf '%s\n' "$tags" | tail -1)

if [ -z "$tag" ]; then
  [ -n "$branch" ] || die "aucun tag ${major}.x dans $path (imageTag='$current')"
  tag=$(printf '%s\n' "$branch" | tail -1)
elif ! printf '%s\n' "$tags" | grep -qxF -- "$tag"; then
  if printf '%s\n' "$all" | grep -qxF -- "$tag"; then
    die "tag '$tag' est un alias mobile (repointé à chaque build) ; tag figé attendu, ex. $(printf '%s\n' "${branch:-$newest}" | tail -1)"
  fi
  die "tag '$tag' inexistant pour $image ; publiés : $(printf '%s\n' "$tags" | paste -sd, - | sed 's/,/, /g')"
elif [ "${tag%%.*}" != "$major" ]; then
  echo "forcé hors branche majeure : ${major}.x -> $tag" >&2
fi

# Une nouvelle majeure publiée n'est pas un incident : on la signale et on l'ignore
if [ -z "$user_tag" ] && [ "${newest%%.*}" != "$major" ]; then
  echo "note : $image:$newest est publié mais ignoré (changement majeur) ; --tag $newest pour forcer" >&2
fi

if [ "$tag" = "$current" ]; then
  echo "déjà à jour : $image:$tag (branche ${major}.x)"
  exit 0
fi

# 2. Digest de l'index multi-arch : ce que l'amont publie, indépendant de l'arch
token=$(
  curl -fsS "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$path:pull" |
    grep -oE '"token"[[:space:]]*:[[:space:]]*"[^"]*"' |
    sed 's/.*:[[:space:]]*"//; s/"$//'
)
[ -n "$token" ] || die "jeton anonyme refusé pour $path"
digest=$(
  curl -sSI \
    -H "Authorization: Bearer $token" \
    -H "Accept: application/vnd.oci.image.index.v1+json" \
    -H "Accept: application/vnd.docker.distribution.manifest.list.v2+json" \
    "https://registry-1.docker.io/v2/$path/manifests/$tag" |
    tr -d '\r' | sed -n 's/^[Dd]ocker-[Cc]ontent-[Dd]igest:[[:space:]]*//p'
)
[ -n "$digest" ] || die "pas de digest pour $image:$tag (tag retiré du registre ?)"

echo "mise à jour : $current -> $tag"

if $dry_run; then
  echo "tag    : $tag"
  echo "digest : $digest"
  echo "hash   : non calculé (--dry-run)"
  exit 0
fi

# 3. Hash du tarball, calculé avec le skopeo du nixpkgs épinglé : c'est lui qui
#    construit le pullImage, un skopeo d'une autre version rendrait un autre hash.
#    (Le pin tack, pas nixosConfigurations : l'éval de la config peut être cassée
#    par du travail en cours, et n'a rien à voir avec cette image.)
pkgs=$(nix eval --impure --raw --expr "((import $repo/.tack) {}).nixpkgs.outPath")
prefetch=$(nix build --impure --no-link --print-out-paths --expr "(import $pkgs {}).nix-prefetch-docker")
hash=$(
  "$prefetch/bin/nix-prefetch-docker" --quiet --json --os linux --arch amd64 \
    --image-name "$image" --image-tag "$tag" --image-digest "$digest" |
    sed -n 's/.*"hash"[[:space:]]*:[[:space:]]*"\(.*\)".*/\1/p'
)
[ -n "$hash" ] || die "hash introuvable dans la sortie de nix-prefetch-docker"

# 4. Réécriture des trois valeurs
sed -i \
  -e "s|^  imageTag = \".*\";|  imageTag = \"$tag\";|" \
  -e "s|^  imageDigest = \".*\";|  imageDigest = \"$digest\";|" \
  -e "s|^  imageHash = \".*\";|  imageHash = \"$hash\";|" \
  "$file"

# 5. Vérification : la dérivation exacte du module doit se réaliser (le tarball
#    est déjà au store, donc instantané). Échoue si digest ou hash ne collent pas.
nix build --impure --no-link --print-out-paths --expr "(import $pkgs {}).dockerTools.pullImage {
  imageName = \"$image\";
  imageDigest = \"$digest\";
  finalImageName = \"$image\";
  finalImageTag = \"$tag\";
  outputHash = \"$hash\";
  outputHashAlgo = \"sha256\";
  os = \"linux\";
}" >/dev/null || die "pullImage refuse digest/hash ; reprendre la valeur 'got:' affichée"

# 6. Le fichier réécrit reste du Nix valide (l'éval complète de la config est une
#    autre gate, à lancer avant le switch).
nix-instantiate --parse "$file" >/dev/null

echo "$image : $current -> $tag ($digest, $hash)"
