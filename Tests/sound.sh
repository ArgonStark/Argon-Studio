#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/sound-check
cargo build --locked --release --offline
cp Sources/ArgonStudio/Resources/*.{png,json} work/sound-check/
swiftc -I Engine/include target/release/libargon_core.a -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Providers,Usage,Runtime,ToolBridge,Renderer,ImagePipeline,ProductStage,FrameWriter,Captions,Inspection,Accessibility,Portable,WorkspaceStore,AudioAnalysis,VoiceService,SoundEngine}.swift Tests/SoundCheck.swift -o work/sound-check/test
work/sound-check/test "$@"
