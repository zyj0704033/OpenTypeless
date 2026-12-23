#!/bin/bash
# Downloads the prebuilt sherpa-onnx static library for Apple silicon into vendor/.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.0.4
name=sherpa-onnx-v$version-osx-arm64-static-no-tts-lib.tar.bz2
sum=c59422852f4af8d8efbc797785b9e0c0b09c973b2fc01020b375f33b08e71d2c
out=vendor/sherpa-onnx
[ -f "$out/.v$version" ] && exit 0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -sSfL --retry 3 -o "$tmp/$name" "https://github.com/k2-fsa/sherpa-onnx/releases/download/v$version/$name"
echo "$sum  $tmp/$name" | shasum -a 256 -c - >/dev/null
rm -rf "$out"
mkdir -p "$out"
tar xjf "$tmp/$name" -C "$out" --strip-components=1
touch "$out/.v$version"
