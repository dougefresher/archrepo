#!/bin/bash
#

for p in helix-editor paru perl-boolean zfsbootmenu k0s-bin k0sctl-bin; do
  (
    cd $p
    makepkg --clean --sign
  )
done
