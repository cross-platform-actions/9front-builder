#!/usr/bin/env sh

# Runs a host rc script inside the guest over rcpu. drawterm exports the
# host's root at /mnt/term in the guest, so the script is read in place.
#
# Usage: rcpu.sh <script> [args...]
#
# Environment: DRAWTERM, RCPU_PORT, AUTH_PORT, RCPU_USER and PASS (read by
# drawterm itself).

set -eux

script="/mnt/term$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
shift

"$DRAWTERM" -G \
  -h "tcp!127.0.0.1!$RCPU_PORT" \
  -a "tcp!127.0.0.1!$AUTH_PORT" \
  -u "$RCPU_USER" \
  -c rc "$script" "$@"
