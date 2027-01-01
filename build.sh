#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p outputs work/build/modules
out="outputs/Argon Studio.app"
if [[ -e "$out" && ( -L "$out" || ! -f "$out/Contents/MacOS/ArgonStudio" ) ]]; then
  print -u2 "Choose a clean output directory before building."
  exit 1
fi
stage=$(mktemp -d "work/build/stage-XXXXXXXX")
app="$stage/Argon Studio.app"
dir="$app/Contents"
mkdir -p "$dir/MacOS" "$dir/Resources"
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build --locked --release --offline
compile_flags=(-I Engine/include target/release/libargon_core.a -framework AVKit -Xlinker -dead_strip)
if [[ "${ARGON_RELEASE:-0}" == 1 ]]; then compile_flags+=(-O); fi
swiftc "${compile_flags[@]}" -swift-version 5 -module-cache-path work/build/modules -target "$(uname -m)-apple-macosx14.0" -j 5 Sources/ArgonStudio/*.swift -o work/build/ArgonStudio
cp work/build/ArgonStudio "$dir/MacOS/"
cp Info.plist "$dir/"
res="Sources/ArgonStudio/Resources"
cp "$res"/*.{png,json,icns} Documentation/{LibrarySources,Attribution,Connections,Audio,UseCases,UsingFootage,Drawing,Continuity,ScreenCut}.md Documentation/Feature-Status.html LICENSE "$dir/Resources/"
for name in Posters Previews Providers Stills; do
  mkdir -p "$dir/Resources/$name"
  cp "$res/$name/"* "$dir/Resources/$name/"
done
mkdir -p "$dir/Resources/Engines/"{Blender,Remotion}
cp Examples/Progress/example.mp4 "$dir/Resources/Engines/Progress.mp4"
cp Examples/Blender/{studio.py,scene.json} "$dir/Resources/Engines/Blender/"
cp Examples/Remotion/{index.jsx,story.json,package.json,package-lock.json} "$dir/Resources/Engines/Remotion/"
mkdir -p "$dir/Resources/Extensions"
cp Extensions/Bundled/*.json "$dir/Resources/Extensions/"
mkdir -p "$dir/Resources/Tutorial"
cp Documentation/Images/{editor,create,frames,drawing,sound,guide,continuity}.jpg "$dir/Resources/Tutorial/"
cp Examples/ScreenCut/brief.json "$dir/Resources/Tutorial/"
mkdir -p "$dir/Resources/argon-studio"/{agents,references}
cp Skills/argon-studio/SKILL.md "$dir/Resources/argon-studio/"
cp Skills/argon-studio/agents/openai.yaml "$dir/Resources/argon-studio/agents/"
cp Skills/argon-studio/references/*.md "$dir/Resources/argon-studio/references/"
mkdir -p "$dir/Resources/Prompts"
cp Prompts/catalog.json "$dir/Resources/Prompts/"
mkdir -p "$dir/Resources/Prompts/media"
cp Prompts/media/*.{jpg,mp4} "$dir/Resources/Prompts/media/"
codesign --force --sign - --identifier studio.argon.local "$app"
codesign --verify --deep --strict "$app"
if [[ -d "$out" ]]; then mv "$out" "$stage/previous.build"; fi
if ! mv "$app" "$out"; then
  [[ -d "$stage/previous.build" ]] && mv "$stage/previous.build" "$out"
  exit 1
fi
# Only remove the backup of our own verified build after a successful replacement.
if [[ -d "$stage/previous.build" && "$stage" == work/build/stage-???????? ]]; then
  python3 -c 'import sys,shutil; shutil.rmtree(sys.argv[1])' "$stage/previous.build"
fi
rmdir "$stage"
print "Built $out"
