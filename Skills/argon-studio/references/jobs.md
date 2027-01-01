# Local project jobs

Run the executable inside the Mac app. The GUI stays closed. FFmpeg and FFprobe must be installed. All paths below are quoted for zsh. Choose a new working directory and a new destination for every command that creates files.

```zsh
studio="$HOME/Applications/Argon Studio.app/Contents/MacOS/ArgonStudio"
"$studio" --studio options
"$studio" --studio sample "starter"
"$studio" --studio create "starter/brief.json" "draft" --edge 540
"$studio" --studio inspect "draft/Project.argon" --text
"$studio" --studio render "draft/Project.argon" "final" --edge 1080 --voice mac
```

`sample` copies a self-contained three-shot English walkthrough. Use a requested language and voice for real work. Standard output is JSON except for help. Standard error has progress and errors. Nonzero exit means the command failed. Fix the cause. Existing folders are never overwritten.

## Create a cut

Write UTF-8 JSON and put approved media copies in the adjacent `Media` folder. Use flat filenames. No paths, symlinks, URLs, provider credentials or shell commands. The editor keeps original files in the portable project, even when cropped or muted. For private sources, use **Mask copies** or supply pre-redacted media.

```json
{
  "name": "Weekly planner demo",
  "brand": "Example",
  "ratio": "9:16",
  "fps": 30,
  "pointer": "click",
  "clicks": true,
  "keepSourceAudio": false,
  "shots": [
    {
      "file": "week.png",
      "seconds": 3,
      "heading": "One week at a glance",
      "caption": "Start with the weekly view.",
      "voiceover": "Open the week to see the empty slots.",
      "x": 0.42, "y": 0.32, "zoom": 3
    },
    {
      "file": "demo.mov",
      "start": 2,
      "seconds": 4,
      "caption": "Drag a task into a free hour.",
      "transition": "Dissolve",
      "effect": "Soft tap",
      "effectDelay": 1.2
    }
  ]
}
```

Use `--studio options` for the exact available values. Omit unknown fields. Time values are seconds. Quote strings, not numbers or booleans.

- Required fields are `name` (up to 90 characters), `shots` (1–1,000), and for each shot `seconds` (0.25–600) plus either `file` or `plate`. A plate ID such as `env-04` loads an illustrated study. Keep studies distinct from evidence of project functionality.
- Optional project fields include `brand`, `brief`, `destination`, `accent` (six hex digits), `ratio` (default 9:16), `fps` (30), `pointer` (none, arrow or click), `clicks` (false), `design` (caption style), `fit`, `burn`, `keepSourceAudio`, `stretch` and `duck` (all true). Set `fit` false to crop. Use `burn` false for sidecar-only subtitles.
- To improve readability, set `backdrop` true, `captionSize` between 0.5 and 2, `captionWidth` between 0.25 and 0.96, and `captionX` and `captionY` between 0 and 1. For a shot with no screen detail and `fit` false, use `cropX` and `cropY` (0–1) and `cropZoom` (1–4). Optional shot `filter` uses the filters list. `sourceGain` (0–3) requires `keepSourceAudio` true.
- Optional shot fields include `start` (video in-point), `caption`, `voiceover`, `grade`, `motion`, `transition`, `effect` (one local Foley name), `effectDelay`, `effectGain` and `credit`. Put the credit on the first use of a source. Keep video ranges within the original duration. A heading alone is a storyboard title.
- For screen details, supply `heading` and normalized `x`, `y` measured from the source's top left. Optionally supply `zoom` (1–8). Alternatively enter a public control name in `label` and let on-device OCR require a unique match. Explicit coordinates take precedence. `sample` sets the source fraction for a recording, default 0.22. Keep screen motion at Still. Pointers and clicks attach only to focused shots.
- For user-supplied audio, add `"tracks": [{"file":"take.wav", "role":"Voice", "offset":0.2, "gain":0.9}]`. Roles are Voice, Effect and Music. Optional fields include `trim` (in-point), `seconds`, `fadeIn`, `fadeOut` and `license`. Track times are absolute. Use a gain between 0 and 3. With no length, playback stops at the first end of source or picture. Music permission notes still need review in the app.
- With `create`, `--voice plan` keeps timed lines without speech and is the default. `none` drops voice lines. `mac` and `piper` generate audio using the user's local settings. Choose Piper only with an appropriate installed language model. During creation, stills may lengthen for narration unless `stretch` is false. A later `render --voice mac` or `render --voice piper` fills unvoiced cues without changing the timeline or regenerating existing tracks. Review long lines and listen for cut-offs.
- For bilingual lessons set each shot's `speaker` to `mac` or `piper` and choose `--voice mixed` at create or render time. Without a speaker, mixed mode assigns Latin-only lines to Mac and Persian-script lines to Piper. Set a speaker explicitly on mixed-script or number-only lines. Check the languages of both installed voices. A single-engine flag forces one engine.
- Use `--edge 360`, `540`, `720`, `1080` or `2160` for the short side in pixels. It is required for render. Without it, create and edit only prepare the project and available sidecars.

## Revise a portable project

In the GUI choose **File → Projects and versions → Create portable folder** if the document refers to media elsewhere. Keep the entire folder together. Use `inspect` for timing and counts. Add `--text` to inspect words and warnings locally. Prepare a UTF-8 changes file of up to 32 lines and 8,192 bytes. Use one target per line and original shot numbers starting at 1. Keep reorder operations separate. Examples follow.

```text
All shots, 9:16, 30 fps, mute source
Shot 2, 3.5 seconds, screen detail, focus 75% 30%, zoom 3x, heading "Open the menu"
شات ۱، زیرنویس «با سه تصویر شروع کن»
Last shot, caption "Try the weekly view"
```

```zsh
"$studio" --studio edit "draft/Project.argon" "revision" --changes "changes.txt" --shot 1 --edge 540
"$studio" --studio render "revision/Project.argon" "delivery" --edge 1080
```

The edit grammar is finite. Verify the returned shot values, Changes.txt and visible frames. Edit the brief for unsupported changes when it is the source of truth. Rebuilding a brief does not include later manual edits. Preserve the previous portable project.

## Hand off

Deliver `Movie.mp4`, `Captions.srt` when present, and a ZIP containing `Project.argon` and `Media/` together with available credits, review and notes. The app opens Project.argon. Check `pendingSpeech` and the rendered movie's audio independently. An audio stream may contain just effects. Review.txt contains sampled estimates. Verify details in the output, especially text near social controls.
