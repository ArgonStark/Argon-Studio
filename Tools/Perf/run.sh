#!/bin/zsh
set -eu
cd "$(dirname "$0")/../.."
mkdir -p work/build/modules
cargo build --locked --release --offline
swiftc -O -swift-version 5 -module-cache-path work/build/modules -I Engine/include target/release/libargon_core.a Sources/ArgonStudio/MediaCore.swift Tools/Perf/Benchmark.swift -o work/build/benchmark
work/build/benchmark
