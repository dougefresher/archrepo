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

msg 'Syncing local repo with remote...'
sync homedir:public_html/python-repo/ repo/

msg 'Deleting old packages...'
# for package in python*; do
#   for pkg in repo/$package-*.*.pkg.tar.zst; do
#     if [ -f $pkg ]; then
#       rm -rf pkg{,.sig}
#       echo "Removed $pkg"
#     fi
#   done
# done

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
