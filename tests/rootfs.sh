#!/bin/sh
# Unpacks Alpine into target/rootfs, which the sandbox tests use as an image. Safe to run again.
set -eu
cd "$(dirname "$0")/.."
[ -x target/rootfs/bin/busybox ] && exit 0
version=3.22.2
mkdir -p target/rootfs.new
curl -fsSL "https://dl-cdn.alpinelinux.org/alpine/v3.22/releases/x86_64/alpine-minirootfs-$version-x86_64.tar.gz" | tar -xz -C target/rootfs.new
mv target/rootfs.new target/rootfs
