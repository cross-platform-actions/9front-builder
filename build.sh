#!/usr/bin/env sh

set -eux

OS_VERSION="$1"; shift
ARCHITECTURE="$1"; shift

# 9front publishes install media as gzip-compressed ISOs; QEMU cannot
# mount a .gz directly. Packer's built-in go-getter decompression works
# but re-downloads 230+ MB on every run because the cached decompressed
# file never matches the upstream .gz checksum. Fetch, verify, and
# decompress here so Packer receives a plain .iso via a file:// URL and
# the cache survives across runs.
arch_vars="var_files/$ARCHITECTURE.pkrvars.hcl"
version_vars="var_files/$OS_VERSION/$ARCHITECTURE.pkrvars.hcl"

image=$(sed -nE 's/^[[:space:]]*image[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$arch_vars")
checksum=$(sed -nE 's/^[[:space:]]*checksum[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$version_vars")

cache="packer_cache"
iso_name="9front-$OS_VERSION.$image.iso"
gz_name="$iso_name.gz"

mkdir -p "$cache"

if [ ! -f "$cache/$iso_name" ]; then
  if [ ! -f "$cache/$gz_name" ]; then
    curl -fL -o "$cache/$gz_name" "http://9front.org/iso/$gz_name"
  fi

  printf '%s  %s\n' "${checksum#sha256:}" "$cache/$gz_name" | shasum -a 256 -c -

  gunzip -c "$cache/$gz_name" > "$cache/$iso_name"
  rm "$cache/$gz_name"
fi

drawterm_commit="cf6a88fe6a256acc097245810f8d3b8a9f9ab977"
drawterm_dir="$cache/drawterm-$drawterm_commit"

if [ ! -x "$drawterm_dir/drawterm" ]; then
  rm -rf "$drawterm_dir"
  git init --quiet "$drawterm_dir"
  git -C "$drawterm_dir" fetch --quiet git://git.9front.org/plan9front/drawterm "$drawterm_commit"
  git -C "$drawterm_dir" checkout --quiet FETCH_HEAD

  case "$(uname -s)" in
    Darwin) drawterm_conf=osx-cocoa ;;
    *) drawterm_conf=unix ;;
  esac

  make -C "$drawterm_dir" CONF="$drawterm_conf"
fi

packer init main.pkr.hcl || packer init .

packer build \
  -var os_version="$OS_VERSION" \
  -var "iso_path=$(pwd)/$cache/$iso_name" \
  -var "drawterm=$(pwd)/$drawterm_dir/drawterm" \
  -var-file "$arch_vars" \
  -var-file "$version_vars" \
  -var-file "var_files/$OS_VERSION/common.pkrvars.hcl" \
  "$@" \
  main.pkr.hcl
