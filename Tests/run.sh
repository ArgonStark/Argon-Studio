#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p work/testsuite work/build/modules
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo test --locked --offline
cargo build --locked --release --offline
engine=(-I Engine/include target/release/libargon_core.a Sources/ArgonStudio/MediaCore.swift)
cp Sources/ArgonStudio/Resources/*.{png,json} work/testsuite/
swiftc "${engine[@]}" -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" Sources/ArgonStudio/{Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Renderer,ImagePipeline,ProductStage,FrameWriter,DrawingRender,Captions,Inspection,Accessibility,Providers,Usage,TimelineCommands,ExtensionSchema,GuideArtwork,FrameSamples,Continuity,Runtime,ToolBridge,WorkspaceStore,PreviewSlice,Experiments,Delivery,AssetBook,Portable,AudioAnalysis}.swift Tests/main.swift -o work/testsuite/tests
work/testsuite/tests
swiftc "${engine[@]}" -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" Sources/ArgonStudio/{Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Directory,Providers,Usage,VoiceService}.swift Tests/ClientCheck.swift -o work/clientcheck
work/clientcheck
swiftc "${engine[@]}" -swift-version 5 -module-cache-path work/build/modules Sources/ArgonStudio/{Project,Content,SoundPlan,Localization,MotionRecipe,Drawing,TrackRecord,Storyboard,Providers,Usage,Renderer,ImagePipeline,ProductStage,FrameWriter,Captions,Inspection,Accessibility,Footage}.swift Tests/FootageCheck.swift -o work/testsuite/footage
work/testsuite/footage

zsh Tests/protocol.sh
python3 Tools/community.py --check --media
zsh Tests/community.sh

zsh Tests/sound.sh
zsh Tests/frames.sh
zsh Tests/screen.sh
zsh Tests/mask.sh
