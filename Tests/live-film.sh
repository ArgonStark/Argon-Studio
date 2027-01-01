#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
if [[ "${1:-}" != --live ]]; then
  echo 'Run with --live to use a signed-in ChatGPT account and fetch silent public footage.'
  exit 2
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/live-film
cargo build --locked --release --offline
cp Sources/ArgonStudio/Resources/*.{png,json} work/live-film/
setopt extended_glob
swiftc -I Engine/include target/release/libargon_core.a -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" -j 5 Sources/ArgonStudio/*.swift~Sources/ArgonStudio/App.swift Tests/LiveFilm.swift -o work/live-film/probe
work/live-film/probe "$@"
