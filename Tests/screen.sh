#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/testsuite
cargo build --locked --release --offline
swiftc -I Engine/include target/release/libargon_core.a -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Providers,Usage,Renderer,ImagePipeline,ProductStage,FrameWriter,PreviewSlice,DrawingRender,ScreenFocus,ScreenCut,Captions,Inspection,Accessibility,Portable,WorkspaceStore,AudioAnalysis,VoiceService,SoundEngine}.swift Tests/ScreenCheck.swift -o work/testsuite/screen
work/testsuite/screen "$@"
