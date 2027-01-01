#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/testsuite
cargo build --locked --release --offline
swiftc -O -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" -I Engine/include target/release/libargon_core.a Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Providers,Usage,Community}.swift Tests/CommunityCheck.swift -o work/testsuite/community
work/testsuite/community "$@"
