#!/usr/bin/env sh

set -eux

if [ $# -ne 1 ]; then
  echo "Usage: $0 <raw image>" >&2
  exit 1
fi

RAW="$1"
TAR="${RAW%.img}.tar"
BUNDLE="$TAR.zst"
ZSTD_DEFAULT_MAX_WINDOW_LOG=27

gnu_tar=$(command -v gtar || echo tar)

"$gnu_tar" --sparse -C "$(dirname "$RAW")" -cf "$TAR" \
  --transform "s|^$(basename "$RAW")\$|disk.img|" "$(basename "$RAW")"
zstd -19 --long="$ZSTD_DEFAULT_MAX_WINDOW_LOG" -T0 --rm -f -o "$BUNDLE" "$TAR"
rm "$RAW"
ls -l "$BUNDLE"
