#!/usr/bin/env sh

set -eux

qemu-system-x86_64 \
  -boot order=c,strict=off \
  -machine type=pc \
  -name 9front-11952-x86-64 \
  -monitor none \
  -device virtio-net,netdev=user.0 \
  -m 4096M \
  -smp 2 \
  -cpu qemu64 \
  -accel hvf \
  -accel kvm \
  -accel tcg \
  -drive if=virtio,file=disk.img,cache=writeback,discard=ignore,format=raw \
  -netdev user,id=user.0,hostfwd=tcp:127.0.0.1:17019-:17019,hostfwd=tcp:127.0.0.1:10567-:567,ipv6=off \
  -display cocoa \
  -cdrom packer_cache/9front-11952.amd64.iso \
  -chardev stdio,id=char0,logfile=packer_cache/serial.log,signal=off \
  -serial chardev:char0 "$@"
