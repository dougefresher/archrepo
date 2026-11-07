#!/bin/bash
#

for p in helix-editor paru perl-boolean zfsbootmenu; do
  (
    cd $p
    makepkg --clean --sign
  )
done
