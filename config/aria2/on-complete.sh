#!/bin/bash
set -euo pipefail

# aria2 supplies GID, file count, and the first file path.
FILE_PATH=${3:-}
[[ -f "$FILE_PATH" && ! -L "$FILE_PATH" ]] || exit 0
DOWNLOADS=$(cd -P -- "$HOME/Downloads" && pwd) || exit 1
parent=$(cd -P -- "${FILE_PATH%/*}" && pwd) || exit 1
case "$parent/" in
  "$DOWNLOADS/"*) ;;
  *) exit 0 ;;
esac
FILE_NAME=${FILE_PATH##*/}
FILE_PATH="$parent/$FILE_NAME"
EXT="${FILE_NAME##*.}"
EXT_LC="$(printf '%s' "$EXT" | tr '[:upper:]' '[:lower:]')"

# It will be moved only if the category is hit; if it is not hit, it will remain in the ~/Downloads root directory.
dest_dir=""

case "$EXT_LC" in
  # images
  jpg|jpeg|png|gif|webp|heic|tif|tiff|bmp|svg)
    dest_dir="$DOWNLOADS/images"
    ;;

  # media
  mp4|mkv|mov|avi|webm|m4v)
    dest_dir="$DOWNLOADS/videos"
    ;;

  # audio
  mp3|m4a|aac|flac|wav|ogg|opus)
    dest_dir="$DOWNLOADS/audio"
    ;;

  # archives
  zip|rar|7z|tar|gz|bz2|xz)
    dest_dir="$DOWNLOADS/archives"
    ;;

  # installers
  dmg|pkg|iso)
    dest_dir="$DOWNLOADS/installers"
    ;;

  # documents
  pdf|txt|md|rtf|doc|docx|ppt|pptx|xls|xlsx)
    dest_dir="$DOWNLOADS/docs"
    ;;
esac

# If the file extension does not match any category, do nothing and leave it in the root of ~/Downloads
[ -z "$dest_dir" ] && exit 0

# Leave already categorized files in place and refuse redirected categories.
[[ "$parent" != "$dest_dir" && ! -L "$dest_dir" ]] || exit 0
mkdir -p "$dest_dir"
target="$dest_dir/$FILE_NAME"
if [[ -e "$target" || -L "$target" ]]; then
  stamp=$(date '+%Y%m%d-%H%M%S')
  target="$dest_dir/${FILE_NAME%.*}-$stamp.${FILE_NAME##*.}"
fi
[[ ! -e "$target" && ! -L "$target" ]] || exit 1
mv -hn "$FILE_PATH" "$target"
[[ ! -e "$FILE_PATH" && ! -L "$FILE_PATH" ]] || exit 1

# Existing download clients can follow the old path for three minutes.
ln -sh "$target" "$FILE_PATH"
(
  sleep 180
  if [ -L "$FILE_PATH" ]; then
    link_dest="$(readlink "$FILE_PATH" || true)"
    if [ "$link_dest" = "$target" ]; then
      rm -f "$FILE_PATH"
    fi
  fi
) >/dev/null 2>&1 &

