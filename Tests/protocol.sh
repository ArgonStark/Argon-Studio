#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/testsuite
cargo build --locked --release --offline
swiftc -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" -I Engine/include target/release/libargon_core.a Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Renderer,ImagePipeline,ProductStage,Captions,Providers,Usage,Runtime,ToolBridge}.swift Tests/ProtocolCheck.swift -o work/testsuite/protocol
cp Sources/ArgonStudio/Resources/*.{png,json} work/testsuite/
work/testsuite/protocol "$@"
