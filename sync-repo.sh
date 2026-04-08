#!/bin/sh

MAGENTA='\e[35m'
BOLD='\e[1m'
RESET='\e[0m'

msg() {
  echo -e "$MAGENTA$BOLD$@$RESET"
}

sync() {
  rsync -a --delete --progress $@
}

msg 'Deleting old packages...'

msg 'Copying packages to repo...'
sync */*.pkg.tar.zst repo/
sync */*.pkg.tar.zst.sig repo/

msg 'Updating repo...'
repo-add \
  --new \
  --prevent-downgrade \
  --include-sigs \
  --sign \
  repo/dougefresh.db.tar.gz */*.pkg.tar.zst
# rm -rf repo/*.old{,.sig}
