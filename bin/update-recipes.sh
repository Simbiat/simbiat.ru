#!/usr/bin/env bash
#
# update-recipes.sh — update all outdated Symfony Flex recipes in one go,
# ending with everything staged (not committed) on top of the current HEAD.
# Run from the repo root (where .git and docker-compose.yml live).

set -euo pipefail

SERVICE=frankenphp            # docker compose service running composer
COMMIT_MSG="Update recipes"   # message for the intermediate commits

die() { echo "ERROR: $*" >&2; exit 1; }

# Returns 0 for yes (or empty input), 1 for no / EOF.
confirm() {
  local answer
  read -r -p "$1" answer || return 1
  [[ -z "$answer" || "${answer,,}" == y* ]]
}

# User declined to continue: leave state as-is and explain how to resume.
stop_manually() {
  echo
  echo "Stopped after $1. Its changes are staged but NOT committed."
  echo "When ready, finish manually — then re-run this script for the rest:"
  echo
  echo "  git reset --soft $BASE"
  echo "  git commit -m \"$COMMIT_MSG\""
  echo "  ./bin/update-recipes.sh"
  exit 0
}

# --- 0. Sanity checks ---------------------------------------------------------
git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
  || die "not inside a git repository (run from the repo root)"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Working tree is not clean:" >&2
  git status --short >&2
  die "commit/stash first — or for dirty submodules: git submodule update --init --recursive --force"
fi

BASE="$(git rev-parse HEAD)"
echo "Base commit: $BASE"

# --- 1. Which recipes are outdated? --------------------------------------------
# Quirk: this command exits 1 when it FINDS outdated recipes — that's normal.
rc=0
list_out="$(docker compose exec -T "$SERVICE" composer recipes --outdated 2>&1)" || rc=$?
(( rc <= 1 )) || { echo "$list_out" >&2; die "could not list recipes (exit $rc)"; }

mapfile -t recipes < <(grep -F '(update available)' <<<"$list_out" | awk '{print $2}')

if (( ${#recipes[@]} == 0 )); then
  echo "No outdated recipes found."
  if grep -qF '(recipe not installed)' <<<"$list_out"; then
    echo "NOTE: some packages have no recipe installed yet — those need 'composer recipes:install <pkg> --force' (not handled here)."
  fi
  exit 0
fi

echo "Updating ${#recipes[@]} recipe(s):"
printf '  * %s\n' "${recipes[@]}"

# --- 2. Update each recipe, accumulating everything on top of $BASE ------------
total=${#recipes[@]}
for i in "${!recipes[@]}"; do
  pkg="${recipes[$i]}"
  echo
  echo "==> [$((i + 1))/$total] $pkg"

  out="$(docker compose exec -T "$SERVICE" composer recipes:update "$pkg" --no-changelog 2>&1)" || {
    echo "$out" >&2
    die "recipes:update failed for $pkg (recovery: 'git reset --soft $BASE' keeps changes, '--hard' discards)"
  }
  echo "$out"

  has_conflicts=0
  if grep -qF 'one or more conflicts' <<<"$out"; then
    has_conflicts=1
    echo
    echo "WARNING: this update reported CONFLICTS — resolve them before committing:"
    echo "         git status   /   git diff --cached"
    if [[ -n "$(git ls-files -u)" ]]; then
      echo "         (unmerged paths still present — edit the files, then 'git add <file>')"
    fi
  fi

  if (( has_conflicts )); then
    confirm "Conflicts resolved? Commit and continue with next recipe? [Y/n] " || stop_manually "$pkg"
  else
    confirm "Commit changes for $pkg and continue? [Y/n] " || stop_manually "$pkg"
  fi

  git reset --soft "$BASE"        # fold everything back onto the base commit

  if (( i < total - 1 )); then
    # Safety net: never commit while the index still has unmerged entries.
    [[ -z "$(git ls-files -u)" ]] \
      || die "unmerged paths still present — resolve them, then: git reset --soft $BASE && git commit -m \"$COMMIT_MSG\" && re-run this script"
    if ! git diff --cached --quiet; then
      git commit -qm "$COMMIT_MSG"
    fi
  fi
done

# --- 3. Everything is staged on top of $BASE, nothing committed -----------------
echo
echo "Done. All recipe changes are STAGED — review, then commit:"
git status --short
echo
echo '  git diff --cached'
echo "  git commit -m \"$COMMIT_MSG\""
