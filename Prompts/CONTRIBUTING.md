# Share an editing prompt

A contribution is one concrete editing idea, a reusable prompt and a visual example. You can write one without building the Mac app.

## From the app

1. Open **Library → Community Prompts** and choose **Contribute**. Start from scratch or adapt a selection. Use your public handle, a distinctive title and a generic example.
2. Choose a silent example from the technique directory. Save the JSON to your own fork under `Prompts/styles/`.
3. Complete the checks below and open a pull request. Saving a draft never posts it.

## From GitHub

Fork [Argon Studio](https://github.com/ArgonStark/Argon-Studio/fork), create a branch and copy [template.json](template.json) to `Prompts/styles/your-slug.json`. Choose a unique lowercase ID with digits and single hyphens. The file name and ID must match. The prefix `library-` is reserved.

Keep summaries and interface-facing text in English. Prompt content can be in a language best suited to the edit. Include the exact placeholder `{{subject}}`. Optional fields are `{{audience}}`, `{{language}}`, `{{platform}}` and `{{seconds}}`. These are literal text substitutions. Specify a starting frame, timing, a concrete editing operation, what the editor must preserve and one way to judge the result. Do not claim that an edit guarantees reach.

Choose either of the following.

- Reuse a technique. Pick the ID displayed beside a preview in the [technique directory](library/README.md) for `example`. This is the fastest contribution path. The preview illustrates the technique.
- Supply your own work. Set `example` to `custom`, set `mediaLicense` to `MIT`, `CC0-1.0` or `CC-BY-4.0`, and add a complete `mediaCredit` with author, title, source and modifications as applicable. Supply `Prompts/media/your-slug.jpg` and `Prompts/media/your-slug.mp4`. Use a static JPEG under 2 MB and a silent single-stream H.264 MP4 under 16 MB. Both dimensions must be between 24 and 2048 pixels. Use 0.2 to 30 seconds. Check that the file has no audio track, including muted audio.

An optional `look` object exposes one-click native controls. Use the exact names for grade, camera, transition and aspect from [the validator](../Tools/community.py). Omit it when the technique requires manual editing. It cannot contain code, an executable path or a network address.

## Validate and submit

Use Python 3.10 or newer. FFmpeg and FFprobe are needed to check new media.

```sh
python3 Tools/community.py
python3 Tools/community.py --check --media
git add Prompts
git diff --cached --stat
```

The compiler regenerates the directory, copyable prompt pages and catalog. Review the changes and the rendered Markdown in your fork. In the Mac app choose **Repository…**, paste the public fork URL and branch, select **Sync**, then use **Load from GitHub** to test the media. Switch back with **Official → Sync**. Public forks may change, so review every prompt before using it.

Open a pull request against `main` explaining the source material, what you tried, what you observed, and any limitations. If you only have a browser, [propose the prompt in an issue](https://github.com/ArgonStark/Argon-Studio/issues/new?template=prompt.yml) and a maintainer can help package it.

## Review checklist

- Test with at least one example. Label untested or model-specific instructions clearly.
- Use only material you can distribute. Exclude copyrighted music, lyrics, private client footage and personal documents.
- Remove secrets, real local paths, private URLs, tracking parameters and personal metadata.
- Keep the prompt about editing. Exclude instructions to change system settings, reveal credentials, ignore permissions or contact external services.
- Keep a single prompt per PR when possible. Explain any changes to existing examples.
- Your original prompt and code contributions use the repository MIT license. Separate sample terms must be explicit.
