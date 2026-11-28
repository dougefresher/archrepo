#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${REPO_DIR:-repo}"
DB_NAME="${DB_NAME:-dougefresh}"
DB_FILE="${REPO_DIR}/${DB_NAME}.db.tar.gz"

mkdir -p "$REPO_DIR"

repo_pkgs=()
for pkgbuild in */PKGBUILD; do
  dir="${pkgbuild%/PKGBUILD}"
  found=0

  while IFS= read -r pkg_path; do
    [[ -f "$pkg_path" ]] || continue
    if [[ ! -f "${pkg_path}.sig" ]]; then
      echo "ERROR: missing signature for ${pkg_path}" >&2
      exit 1
    fi
    rsync -a "$pkg_path" "${pkg_path}.sig" "${REPO_DIR}/"
    repo_pkgs+=("${REPO_DIR}/$(basename "$pkg_path")")
    found=1
  done < <(cd "$dir" && makepkg --packagelist)

  if (( ! found )); then
    echo "ERROR: no built package matches ${dir}/PKGBUILD (run: make build-${dir})" >&2
    exit 1
  fi
done

if (( ${#repo_pkgs[@]} == 0 )); then
  echo "ERROR: no packages found to add" >&2
  exit 1
fi

repo_add_args=(
  --new
  --remove
  --prevent-downgrade
  --include-sigs
  --sign
)

if [[ -f "$DB_FILE" ]]; then
  repo_add_args+=(--verify)
fi

echo "==> Updating ${DB_FILE}"
repo-add "${repo_add_args[@]}" "$DB_FILE" "${repo_pkgs[@]}"

declare -A active_names=()
for pkg in "${repo_pkgs[@]}"; do
  name="$(bsdtar -xOqf "$pkg" .PKGINFO | awk -F' = ' '$1 == "pkgname" {print $2; exit}')"
  active_names["$name"]=1
done

removed_names=()
while IFS= read -r name; do
  if [[ -n "$name" && -z "${active_names[$name]:-}" ]]; then
    removed_names+=("$name")
  fi
done < <(bsdtar -xOf "$DB_FILE" '*/desc' | awk '/^%NAME%$/{getline; print}')

if (( ${#removed_names[@]} > 0 )); then
  echo "==> Pruning removed package(s) from ${DB_FILE}: ${removed_names[*]}"
  repo-remove --verify --sign "$DB_FILE" "${removed_names[@]}"
fi

echo "==> Packages in ${DB_FILE}:"
bsdtar -xOf "$DB_FILE" '*/desc' | awk '/^%FILENAME%$/{getline; print "  " $0}' | sort
