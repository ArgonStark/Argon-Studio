# Contributing to Argon Studio

An editing idea, reproducible issue, better example, language test or code change can help someone finish a video.

## Share an edit

Follow [the prompt contribution guide](Prompts/CONTRIBUTING.md) to add one reusable edit, a worked example and a silent preview. No build is required to [suggest a prompt](https://github.com/ArgonStark/Argon-Studio/issues/new?template=prompt.yml). A new creator should be able to judge the result using their own material.

## Share a project tool

Use [Extensions](Extensions/README.md) for tools with editable fields or an external render job. Add a data-only JSON manifest, a fictional worked example and a test for the receiving screen. Validate the sample with the native test suite and check that it never sends a request on installation. Keep executable renderer examples separate from their manifest.

## Work on the app

1. Fork the repository and branch from `main`. Write down which creator workflow you are improving and how you will check it.
2. Use [the native build instructions](README.md#build-on-macos) or the [companion guide](Desktop/README.md). Use synthetic source files for everything you share. Keep work in `work/` and build products in `outputs/`.
3. Implement the smallest coherent change. Include tests, check migration of older projects and update relevant documentation. Use English for controls and documentation. Preserve Unicode, right-to-left content, mixed scripts and caption timings.
4. Review your changes with `git diff --check` and `git diff --cached --stat`. Open a pull request with the use case, screenshots or a small example, platform, commands and results. Mention anything untested and any new permissions or dependencies.

Code and original prompt contributions use the [MIT license](LICENSE). Include explicit source and license details for media. Leave out private projects, account data, downloaded songs, credentials, machine-specific paths and build artifacts. Report sensitive issues through [the security process](SECURITY.md).

## Where things live

| Area | Files |
| --- | --- |
| Native interface and project model | `Sources/ArgonStudio/App.swift`, `Studio.swift`, `Project.swift` and the individual SwiftUI rooms |
| Brief, planning and editing | `Content.swift`, `Storyboard.swift`, `Director.swift` and `Renderer.swift` |
| Agent, services and account boundaries | `Runtime.swift`, `ToolBridge.swift`, `Providers.swift` and `VoiceService.swift` |
| Rust core and C ABI | `Engine/src`, `Engine/include` and `MediaCore.swift` |
| Local data and project exchange | `WorkspaceStore.swift`, `Portable.swift` and `Desktop/engine.py` |
| Gallery and community | `Sources/ArgonStudio/Resources`, `Prompts/styles`, `Tools/Gallery` and `Tools/community.py` |
| Tests and CI | `Tests`, `Desktop/check.py` and `.github/workflows/verify.yml` |

## Verify changes

Run these from the root on a development Mac. The native checks require FFmpeg and FFprobe. The gallery check decodes all videos when `ARGON_DECODE` is 1.

```sh
cargo fmt --all --check
zsh Tests/run.sh
ARGON_DECODE=1 python3 Tests/check_gallery.py
python3 Tools/features.py --check
ARGON_RELEASE=1 zsh build.sh
codesign --verify --deep --strict "outputs/Argon Studio.app"
```

The native UI smoke test creates a separate sample session, writes snapshots, exercises the timeline and exits. Run it in a logged-in graphical session after building.

```sh
mkdir -p work/windows
"outputs/Argon Studio.app/Contents/MacOS/ArgonStudio" --studio-check "$PWD/work/windows"
```

Use `zsh Tools/Perf/run.sh` for the local timing comparison. It checks specific routines on synthetic input. Report the hardware and input with a result. This benchmark does not measure entire exports.

### Opt-in checks

- `zsh Tests/community.sh --live` fetches the public prompt catalog and sample files.
- `zsh Tests/protocol.sh --cli` checks a local Codex installation, account protocol and empty ephemeral threads. `--live-demo` sends a short sample storyboard prompt using your signed-in account and may consume account capacity. The alternative `--live-query` sends an invented release question and dummy tool definition to test a JSON draft. It never calls a release service.
- `zsh Tests/sound.sh --mac-voice` synthesizes a sample locally. `--directory` reads the public OpenRouter speech catalog.
- `zsh Tests/frames.sh --ocr` checks text recognition locally. `--live` sends three public Argon Studio demonstration frames to an isolated Codex turn using the signed-in account.
- `zsh Tests/live-film.sh --live` uses a connected account and public footage services. Review the source, usage and output before running. Keep downloaded material outside the repository.

### Rebuild examples

For a new technique, add a stable ID to `Library.json` and a matching bilingual study to `Examples.json`. Review how the category is illustrated in `Tools/Gallery/frame.js`. To render an individual preview, install a compatible Google Chrome, Node and FFmpeg. Replace the example ID below as appropriate.

```sh
npm ci --prefix Tools/Gallery --ignore-scripts
node Tools/Gallery/build.cjs --only mg-chart
python3 Tools/community.py
python3 Tools/community.py --check --media
python3 Tests/check_gallery.py
```

The generator uses system fonts. Check for missing glyphs and unintended binary changes. Commit only the intended files and generated indexes. For the feature map, change `Documentation/Features.md` and regenerate `Documentation/Feature-Status.html` with `python3 Tools/features.py`.
