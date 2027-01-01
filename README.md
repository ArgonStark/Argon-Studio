# Argon Studio

Make a video about something you built. Start with a short brief and your own screen recordings, shape the shots on a timeline, then export a captioned cut with narration, covers and credits.

[Watch the silent product tour](Prompts/media/studio-feature-demo.mp4) · [Browse community prompts](Prompts/README.md) · [Build on macOS](#build-on-macos) · [Contribute](CONTRIBUTING.md)

![Argon Studio on macOS with a sample sequence on the timeline](Documentation/Images/editor.jpg)

## Make a cut from a Codex chat

In the Mac app, choose **Codex → Copy project prompt**. Paste it into Codex, add your goal and the files you want it to use. The included [Codex skill](Skills/argon-studio/SKILL.md) guides the chat through the same local renderer, timeline, voice tools and output review. It also works with a [portable project and a short changes file](Skills/argon-studio/references/jobs.md#revise-a-portable-project). A job creates a fresh folder. Keep `Project.argon` together with `Media` to make later edits.

> Use only the two redacted screenshots I attached. Make a 15-second vertical demo for first-time users. Begin with the finished view, point to the real control and show the result. Use Persian captions, leave narration as editable cues, and give me a preview, SRT and portable project.

To test the [example](Examples/ScreenCut/brief.json) after building, run the following from the repository root. The CLI uses installed tools and makes no provider requests. The Codex conversation itself uses the account and access you selected.

```zsh
studio="outputs/Argon Studio.app/Contents/MacOS/ArgonStudio"
"$studio" --studio sample "./first-job"
"$studio" --studio create "./first-job/brief.json" "./first-cut" --edge 540
```

Read the [job format](Skills/argon-studio/references/jobs.md) for media, voice, effects, library art and project edits.

## Try a first edit

For an editable example, choose **Create → Open tutorial**. Try the English or Persian script. Each screen has its own replaceable image, zoom target, animated pointer and sound cue. The optional narration uses local voices. See [six-shot tutorial and local edit examples](Documentation/UseCases.md#first-cut-with-the-built-in-tutorial).

In **Create → Project content**, choose **Feature demo**. Import a recording of a change someone can see. Use a test account and hide notifications. Enter one confirmed step per line or select a few lines from a README using **From notes**. Choose **Build local storyboard** to try the edit offline, or **Use in Director** to review a prompt before sending it to a connected model.

> Make a 20-second feature demo for a first-time visitor. Open on the finished board. Show where to add a column, drag one card into it, then hold the result for two seconds. Keep the whole interface visible. Use only my recording. Preserve its speech and add one quiet tap.

1. Inspect the shots, text and timing. Attach the right footage to every draft image. Use **Build timeline** to start editing.
2. Open **Sound studio**. Try [a two-voice lesson](Documentation/Audio.md#two-local-voices-in-one-lesson) or plan voice, effects or the placement of an imported music track. Adjust a cue and regenerate that line alone.
3. Review the cut on mute and with sound. Save a version, try a second opening and export. Reuse the identity for the next episode.

[Ten production workflows](Documentation/UseCases.md) · [Review your footage](Documentation/UsingFootage.md) · [Speech and sound](Documentation/Audio.md) · [Platform and creative references](Documentation/LibrarySources.md)

| Start with evidence | Place sound by shot |
| --- | --- |
| ![Feature brief](Documentation/Images/brief.jpg) | ![Voice and effects](Documentation/Images/sound.jpg) |

### Turn a recording into shots

Open **Create → Review frames**. If the material includes private information, [make masked copies first](Documentation/UsingFootage.md#mask-private-areas). Sample a recording and search for on-screen labels locally. Use the selected timestamps to set in points on a draft. You can also send just the reviewed pictures to a visual model for a storyboard or ask which shot makes the result clearest.

![Review frames sampled from a product tour](Documentation/Images/frames.jpg)

### Find the right control

Put one control in quotes per line or let the director suggest labels. With the screens linked, choose **[Screen cut](Documentation/ScreenCut.md) → Find quoted labels**. Check each detail, choose a pointer and prepare the voice. Build the result as a separate project.

![Local label search with a magnified detail](Documentation/Images/screen-cut.jpg)

### Show where to click

Choose **Editor → Layers → Add → Drawing** for a [vector animation](Documentation/Drawing.md). Park on the right frame, place a click pulse, draw an arrow or build a frame-by-frame animation. Keep the graphic editable and check it in every delivery format.

![Editing an arrow over a recorded tutorial in Drawing](Documentation/Images/drawing.jpg)

### Give a series a familiar guide

Choose **Characters and continuity** in the project menu. Draw three original poses locally or attach your own artwork. Place each pose on the shots where it belongs. [Review the rendered frames](Documentation/Continuity.md) before saving a kit for the next episode.

![A reference and rendered character layers across three shots](Documentation/Images/continuity.jpg)

## What is in the Mac app

- **Director** builds a timed, editable shot list. Codex uses the local App Server for ChatGPT sign-in, model selection, optional research, specialist delegation and reviewable requests to other providers. A local planner works from supplied material without a model.
- **Editing** includes a primary sequence with timed layers, captions and overlapping audio, crop, speed ramps, moves, transitions, keyframes, grades, selective regeneration and undo. The Live viewer can loop a shot window, a sequence or the full edit with synchronized sound. Drag the time ruler to seek, step with ⌘[ and ⌘], then split with ⌘B. The layout button next to Timeline saves panel arrangements for directing, audio, graphics and review.
- **Projects** store brand kits, cast notes, calendars, reference boards, versions, reusable assets and templates. Export a portable folder to move media between machines. Projects live on the Mac.
- **Media** can come from recordings, imports, Rust motion scenes, public video search, provider generation, local ComfyUI or the [Blender and Remotion examples](Examples/README.md). Automatic search targets eligible Wikimedia Commons video files and keeps source credits. Check rights and context before publication.
- **Delivery** supports batches, platform framing guides, A/B openings, captions including right-to-left text, quality reports, covers, post drafts and imported performance data. Review the final upload in the destination app.
- **Language** in the interface is English. Content can use other languages. The library includes English and Persian hooks.

See the [feature map](Documentation/Features.md) for implementation details and limits across the 143 requested capabilities.

## Community Prompts

![Community prompt browser](Documentation/Images/community.jpg)

Browse [41 reusable editing briefs](Prompts/README.md) and [419 technique studies](Prompts/library/README.md). Every entry has a prompt and a silent visual example. Some include a native look. Others teach a technique that needs different source material or production tools. A preview illustrates the idea and does not predict a model's output.

Open **Library → Community Prompts** for the bundled catalog. **Sync GitHub** resolves a public repository revision. Load a sample on demand and reuse the saved copy offline. You can select a public fork, inspect its examples and return to the official catalog. A sync cannot execute project code or authorize model calls.

[Share a prompt](Prompts/CONTRIBUTING.md) or [suggest one in the browser](https://github.com/ArgonStark/Argon-Studio/issues/new?template=prompt.yml). Sample projects include [a product tour](Prompts/edits/studio-feature-demo.md), [a 3D reveal](Prompts/edits/orbit-identity.md) and [motion graphics](Prompts/edits/data-in-motion.md).

## Reusable project tools

Choose **Library → Extensions** to try [nine working forms](Extensions/README.md) for release notes, a Persian hook, narration direction, zooming into a screen, editing metrics, planning exports and more. **Save template → Duplicate with my values** keeps a personal copy on this Mac. **Inspect JSON** reviews a contributor's file before installation. The [external renderer example](Examples/Progress/README.md) turns a reviewed job into a three-second motion graphic.

![A project brief with a worked example and prompt preview](Documentation/Images/extensions.jpg)

## Build on macOS

The native target is macOS 14 or later. Development and local tests use Apple silicon. Use Xcode or its command line tools with a recent Swift compiler, a stable Rust toolchain with Cargo, Python 3.10+ and FFmpeg with FFprobe and H.264 support. Use a Rust toolchain compatible with your deployment target. The workspace has no third-party Rust crates.

```sh
git clone https://github.com/ArgonStark/Argon-Studio.git
cd Argon-Studio
swiftc --version
cargo --version
ffmpeg -version
ffprobe -version
ARGON_RELEASE=1 zsh build.sh
open "outputs/Argon Studio.app"
```

The build produces a locally ad-hoc signed bundle. Public distribution with a verified developer identity and notarization requires separate release work. Keep FFmpeg and FFprobe installed. Set tool paths in the app if they are outside the usual locations. A smaller [desktop companion](Desktop/README.md) supports editing portable projects on Windows and shares the Rust engine for timing, screen geometry, analysis, animation and effects.

## Connect tools when you need them

![AI connections and provider options](Documentation/Images/connections.jpg)

1. Open **AI connections** and select Codex to use a supported local CLI or Codex installation. Sign in through the account flow. Account access, models, usage and capabilities vary.
2. For a separate service, enter its key in the app, select the task model and allow access in the current project. Enter your own estimate and budget. Keys go to the macOS Keychain. Review what will leave the Mac before submitting.
3. In **Plan production**, Codex can propose calls for the enabled services. Review the provider, destination shot and prompt before running a request. Provider charges and account limits are separate. Cost estimates are local records.
4. For a completely local session, use imported material, the local board, Rust motion and effects, and an installed voice. Music discovery supplies dated track names, artists and sources. Bring an authorized audio file to edit to a song.

[Provider details and data flow](Documentation/Connections.md) · [Security](SECURITY.md) · [Source and asset notices](Documentation/Attribution.md)

See [project costs and usage](Documentation/Connections.md#project-costs-and-usage) for local estimates, provider counters, previous requests and a render timing sample.

## Development

```sh
cargo test --offline --locked
zsh Tests/run.sh
ARGON_DECODE=1 python3 Tests/check_gallery.py
```

After building, run `python3 Tests/cli.py` to exercise the signed bundle, its skill, multilingual changes and the portable project handoff. The default tests use local fixtures and synthetic media. Network and account checks are separate and opt-in. See [the contribution guide](CONTRIBUTING.md) to run them or rebuild examples.

Code and original prompt text are available under [MIT](LICENSE). Third-party marks, models, software and credited samples retain their own terms. Argon Studio is an independent project.
