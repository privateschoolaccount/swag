#!/usr/bin/env bash
# Package the MUI 3 Anaconda GTK theme as an Anaconda updates image.
#
# Anaconda's live root is patched with the contents of an updates image before
# the installer starts (see dracut's 90dmsquash-live/apply-live-updates.sh), so
# the archive paths are relative to /: usr/share/anaconda/anaconda-gtk.css and
# usr/share/anaconda/pixmaps/mui3-logo.svg.
#
# Usage: ./installer-theme/build-updates.sh [OUTPUT]
set -euo pipefail
umask 022

theme_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
output="${1:-updates.img}"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

install -d -m 0755 "$stage/usr/share/anaconda/pixmaps"
install -m 0644 "$theme_dir/anaconda-gtk.css" "$stage/usr/share/anaconda/anaconda-gtk.css"
install -m 0644 "$theme_dir/mui3-logo.svg" "$stage/usr/share/anaconda/pixmaps/mui3-logo.svg"

(
    cd "$stage"
    find . -mindepth 1 -depth -print | cpio --quiet -o -H newc -R 0:0
) | gzip -9n > "$output"

printf 'Wrote %s (%s bytes)\n' "$output" "$(stat -c %s "$output")"
