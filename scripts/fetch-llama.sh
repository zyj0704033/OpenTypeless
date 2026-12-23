#!/bin/bash
# Downloads the prebuilt llama.cpp libraries for Apple silicon into vendor/.
# The headers in Sources/CLlama/llama must come from the same release.
set -euo pipefail
cd "$(dirname "$0")/.."
version=b13656
name=llama-$version-bin-macos-arm64.tar.gz
sum=4b1d5e8023ec516558b4bb900bee3c2746a64fb86d8c606c54034f05ca635013
out=vendor/llama
[ -f "$out/.$version" ] && exit 0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -sSfL --retry 3 -o "$tmp/$name" "https://github.com/ggml-org/llama.cpp/releases/download/$version/$name"
echo "$sum  $tmp/$name" | shasum -a 256 -c - >/dev/null
mkdir "$tmp/x"
tar xzf "$tmp/$name" -C "$tmp/x" --strip-components=1
rm -rf "$out"
mkdir -p "$out/lib"
cp -a "$tmp"/x/libggml*.dylib "$tmp"/x/libllama.*dylib "$tmp"/x/libmtmd.*dylib "$out/lib/"
cp "$tmp"/x/LICENSE* "$out/" 2>/dev/null || true
touch "$out/.$version"
