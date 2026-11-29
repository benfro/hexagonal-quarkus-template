#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./init.sh [--dry-run] <new-group-id> <new-artifact-prefix> [<new-db-name>]

Rewrites this template's placeholder Maven groupId/package ("se.example.order")
to your own, and prefixes the module artifactIds (currently the bare layer
names "domain", "application", "adapter-in-rest", "adapter-out-persistence",
"bootstrap", "parent") with your chosen prefix, in place.

  --dry-run              print what would change, without touching anything
  <new-group-id>         also used as the base package, e.g. com.acme.shop
  <new-artifact-prefix>  e.g. shop -> shop-domain, shop-application,
                         shop-adapter-in-rest, shop-adapter-out-persistence,
                         shop-bootstrap, shop-parent
  <new-db-name>          optional. Renames the local/dev database
                         ("order_service") everywhere it's hardcoded:
                         bootstrap/src/main/docker/init-db.sql and the
                         %local-db default in application.properties. Prod
                         is unaffected either way - it always takes the name
                         from DB_URL.

Example:
  ./init.sh com.acme.shop shop shop_service

This only renames Maven coordinates, the Java base package, and (if given)
the local database name. It does NOT rename the "Order" example domain
(Order, OrderLine, the orders table, the /orders REST endpoint, ...) - that's
sample business logic meant for you to replace by hand. See README.md, "Using
this as a template". It also does NOT touch quarkus.application.name - that's
left as the placeholder "change-me" in
bootstrap/src/main/resources/application.properties for you to set by hand.

Run this once, right after cloning, before adding your own code. If this
isn't already a git repository, commit first (git init && git add -A &&
git commit -m init) so the change is reversible.
EOF
}

DRY_RUN=false
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=true
  shift
fi

if [[ $# -ne 2 && $# -ne 3 ]]; then
  usage
  exit 1
fi

NEW_GROUP_ID="$1"
NEW_ARTIFACT_PREFIX="$2"
NEW_DB_NAME="${3:-}"

OLD_GROUP_ID="se.example.order"
OLD_DB_NAME="order_service"
MODULE_ARTIFACT_IDS=(domain application adapter-in-rest adapter-out-persistence bootstrap parent)

PKG_RE='^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$'
PREFIX_RE='^[a-z][a-z0-9]*(-[a-z0-9]+)*$'
DB_NAME_RE='^[a-z_][a-z0-9_]*$'

if [[ ! "$NEW_GROUP_ID" =~ $PKG_RE ]]; then
  echo "error: '$NEW_GROUP_ID' doesn't look like a valid Java groupId/package (e.g. com.acme.shop)" >&2
  exit 1
fi
if [[ ! "$NEW_ARTIFACT_PREFIX" =~ $PREFIX_RE ]]; then
  echo "error: '$NEW_ARTIFACT_PREFIX' should be lowercase, hyphen-separated (e.g. shop, acme-shop)" >&2
  exit 1
fi
if [[ -n "$NEW_DB_NAME" && ! "$NEW_DB_NAME" =~ $DB_NAME_RE ]]; then
  echo "error: '$NEW_DB_NAME' doesn't look like a valid Postgres identifier (lowercase, underscores, e.g. shop_service)" >&2
  exit 1
fi

cd "$(dirname "$0")"

if [[ "$DRY_RUN" == false && ! -d .git ]]; then
  echo "warning: no .git directory here. This rewrites files and moves directories" >&2
  echo "         in place with no undo. Consider 'git init && git add -A && git commit" >&2
  echo "         -m init' first so you can diff/revert if needed." >&2
  read -r -p "Continue anyway? [y/N] " reply
  [[ "$reply" =~ ^[Yy]$ ]] || exit 1
fi

echo "groupId / base package : $OLD_GROUP_ID -> $NEW_GROUP_ID"
echo "module artifactIds     : domain/application/adapter-in-rest/adapter-out-persistence/bootstrap/parent -> ${NEW_ARTIFACT_PREFIX}-*"
echo "app name (properties)  : left as-is (\"change-me\") - set quarkus.application.name by hand"
if [[ -n "$NEW_DB_NAME" ]]; then
  echo "local db name          : $OLD_DB_NAME -> $NEW_DB_NAME"
else
  echo "local db name          : left as-is (\"$OLD_DB_NAME\") - pass a third argument to rename it"
fi
[[ "$DRY_RUN" == true ]] && echo "(dry run - no files will be changed)"
echo

apply_text_replacement() {
  local pattern="$1" replacement="$2" file="$3"
  grep -qF -- "$pattern" "$file" || return 0
  if [[ "$DRY_RUN" == true ]]; then
    echo "would update: $file ($pattern -> $replacement)"
  else
    sed "s#${pattern}#${replacement}#g" "$file" > "${file}.tmp" && mv "${file}.tmp" "$file"
  fi
}

# groupId/package: a long, unique dotted name, safe to rewrite anywhere it appears.
while IFS= read -r -d '' file; do
  apply_text_replacement "$OLD_GROUP_ID" "$NEW_GROUP_ID" "$file"
done < <(find . \( -path './.git' -o -name target \) -prune -o \
  \( -name 'pom.xml' -o -name '*.properties' -o -name '*.java' -o -name '*.md' \) -print0)

# local db name: only the two files that actually wire it up. README prose mentions of
# "order_service" are left for you to update by hand if you rename it.
if [[ -n "$NEW_DB_NAME" ]]; then
  apply_text_replacement "$OLD_DB_NAME" "$NEW_DB_NAME" "bootstrap/src/main/docker/init-db.sql"
  apply_text_replacement "$OLD_DB_NAME" "$NEW_DB_NAME" "bootstrap/src/main/resources/application.properties"
fi

# module artifactIds: bare layer names ("domain", "application", ...) collide with ordinary
# prose and package segments, so only rewrite them inside the exact <artifactId> tag, and only
# in pom.xml files.
while IFS= read -r -d '' file; do
  for artifact_id in "${MODULE_ARTIFACT_IDS[@]}"; do
    apply_text_replacement "<artifactId>${artifact_id}</artifactId>" \
      "<artifactId>${NEW_ARTIFACT_PREFIX}-${artifact_id}</artifactId>" "$file"
  done
done < <(find . \( -path './.git' -o -name target \) -prune -o -name 'pom.xml' -print0)

OLD_PKG_PATH=$(printf '%s' "$OLD_GROUP_ID" | tr '.' '/')
NEW_PKG_PATH=$(printf '%s' "$NEW_GROUP_ID" | tr '.' '/')

pkg_dirs=()
while IFS= read -r -d '' dir; do
  pkg_dirs+=("$dir")
done < <(find . \( -path './.git' -o -name target \) -prune -o \
  -type d -path "*/src/*/java/${OLD_PKG_PATH}" -print0)

for dir in "${pkg_dirs[@]}"; do
  base="${dir%/"$OLD_PKG_PATH"}"
  dest="$base/$NEW_PKG_PATH"
  if [[ "$DRY_RUN" == true ]]; then
    echo "would move: $dir -> $dest"
  else
    mkdir -p "$(dirname "$dest")"
    mv "$dir" "$dest"
    rmdir -p "$(dirname "$dir")" 2>/dev/null || true
  fi
done

if [[ "$DRY_RUN" == true ]]; then
  echo
  echo "Dry run complete - nothing was changed."
else
  echo
  echo "Done. Next:"
  echo "  mvn install"
  echo "Then set quarkus.application.name in bootstrap/src/main/resources/application.properties,"
  echo "replace the sample Order domain (see README.md), and delete this script if you won't"
  echo "need it again."
fi
