#!/usr/bin/env bash
set -euo pipefail

if (( $# > 0 )); then
  packages=("$@")
else
  packages=()
  for pkgbuild in */PKGBUILD; do
    packages+=("${pkgbuild%/PKGBUILD}")
  done
fi

for p in "${packages[@]}"; do
  if [[ ! -f "$p/PKGBUILD" ]]; then
    echo "ERROR: $p/PKGBUILD not found" >&2
    exit 1
  fi
  echo "==> Building $p"
  (
    cd "$p"
    makepkg --clean --sign --force
  )
done
