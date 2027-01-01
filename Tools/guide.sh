#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p work/build/modules work/guide-film
cargo build --locked --release --offline
swiftc -I Engine/include target/release/libargon_core.a -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" Sources/ArgonStudio/{MediaCore,Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Providers,Usage,Renderer,ImagePipeline,ProductStage,FrameWriter,PreviewSlice,DrawingRender,GuideArtwork,Continuity,FrameSamples,Captions,Inspection,Accessibility,Portable,WorkspaceStore,AudioAnalysis,VoiceService,SoundEngine}.swift Tools/GuideFilm.swift -o work/guide-film/preview
work/guide-film/preview "$@"
