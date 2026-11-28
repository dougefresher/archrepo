#!/usr/bin/env bash
set -euo pipefail

TAG="${TAG:-stable}"
REPO_DIR="${REPO_DIR:-repo}"
DB_NAME="${DB_NAME:-dougefresh}"
DRY_RUN="${DRY_RUN:-0}"
DB_FILE="${REPO_DIR}/${DB_NAME}.db.tar.gz"

if [[ ! -f "$DB_FILE" ]]; then
  echo "ERROR: ${DB_FILE} not found (run: make sync)" >&2
  exit 1
fi

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

mapfile -t db_pkgs < <(bsdtar -xOf "$DB_FILE" '*/desc' | awk '/^%FILENAME%$/{getline; print}' | sort)
if (( ${#db_pkgs[@]} == 0 )); then
  echo "ERROR: no packages indexed in ${DB_FILE}" >&2
  exit 1
fi

pkg_assets=()
for f in "${db_pkgs[@]}"; do
  for path in "${REPO_DIR}/${f}" "${REPO_DIR}/${f}.sig"; do
    if [[ ! -f "$path" ]]; then
      echo "ERROR: missing asset ${path}" >&2
      exit 1
    fi
    pkg_assets+=("$path")
  done
done

# Pacman fetches the unsuffixed .db/.files names and their detached signatures.
meta_assets=(
  "${REPO_DIR}/${DB_NAME}.db"
  "${REPO_DIR}/${DB_NAME}.db.sig"
  "${REPO_DIR}/${DB_NAME}.files"
  "${REPO_DIR}/${DB_NAME}.files.sig"
)
for path in "${meta_assets[@]}"; do
  if [[ ! -e "$path" ]]; then
    echo "ERROR: missing metadata asset ${path}" >&2
    exit 1
  fi
done

if ! gh release view "$TAG" >/dev/null 2>&1; then
  echo "==> Creating release ${TAG}"
  run gh release create "$TAG" --latest "${pkg_assets[@]}" "${meta_assets[@]}"
  exit 0
fi

declare -A remote_digests=()
while IFS=$'\t' read -r name digest; do
  [[ -n "$name" ]] && remote_digests["$name"]="$digest"
done < <(gh release view "$TAG" --json assets --jq '.assets[] | "\(.name)\t\(.digest)"')

declare -A desired=()
upload_pkgs=()
for path in "${pkg_assets[@]}"; do
  name="$(basename "$path")"
  desired["$name"]=1
  local_digest="sha256:$(sha256sum "$path" | awk '{print $1}')"
  if [[ "${remote_digests[$name]:-}" != "$local_digest" ]]; then
    upload_pkgs+=("$path")
  fi
done

upload_meta=()
for path in "${meta_assets[@]}"; do
  name="$(basename "$path")"
  desired["$name"]=1
  local_digest="sha256:$(sha256sum "$path" | awk '{print $1}')"
  if [[ "${remote_digests[$name]:-}" != "$local_digest" ]]; then
    upload_meta+=("$path")
  fi
done

stale_assets=()
for name in "${!remote_digests[@]}"; do
  if [[ -z "${desired[$name]:-}" ]]; then
    stale_assets+=("$name")
  fi
done
if (( ${#stale_assets[@]} > 0 )); then
  mapfile -t stale_assets < <(printf '%s\n' "${stale_assets[@]}" | sort)
fi

# Upload packages before updating the DB so concurrent pacman runs never 404.
if (( ${#upload_pkgs[@]} > 0 )); then
  echo "==> Uploading ${#upload_pkgs[@]} package asset(s)"
  run gh release upload "$TAG" --clobber "${upload_pkgs[@]}"
else
  echo "==> Package assets already up to date"
fi

if (( ${#upload_meta[@]} > 0 )); then
  echo "==> Updating ${#upload_meta[@]} repo metadata asset(s)"
  run gh release upload "$TAG" --clobber "${upload_meta[@]}"
else
  echo "==> Repo metadata assets already up to date"
fi

if (( ${#stale_assets[@]} > 0 )); then
  echo "==> Removing ${#stale_assets[@]} stale asset(s)"
  for name in "${stale_assets[@]}"; do
    run gh release delete-asset "$TAG" "$name" --yes
  done
else
  echo "==> No stale remote assets to remove"
fi
