#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p work/build/modules work/showcase
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build --locked --release --offline
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-cache-path work/build/modules -I Engine/include target/release/libargon_core.a Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Portable,Localization,MotionRecipe,Drawing,FrameWriter,TrackRecord,Storyboard,Renderer,ImagePipeline,ProductStage,Captions,Inspection,Accessibility}.swift Tools/Showcase.swift -o work/build/showcase
work/build/showcase "$PWD/work/showcase"
