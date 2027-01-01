# Project extensions

A Studio extension is a small, inspectable form. An editor fills out the fields, reviews the result and opens it in the appropriate part of the Mac app. The installed file has no network, file, process or credential permissions.

![A feature demo form and the resulting brief](../Documentation/Images/extensions.jpg)

## Use a tool

Open **Library → Extensions** or the puzzle piece in **Create**. Start with **One feature in 20 seconds**. Enter an actual action, a visible result and the language for the script. Review the full text on the right. Append it to the current draft or replace the draft. **Open in Create** leaves the actual storyboard request up to you.

**Save template → Duplicate with my values** writes a personal copy with the current answers as its defaults. Those defaults persist across projects on this Mac. Normal typing remains in memory for the current project. **Reset fields** restores the installed defaults. Use the bin button to remove an installed copy. Built-in examples stay available.

**Save template → Export installed JSON** exports the stored defaults, which can include personal data in a copy. Inspect **Manifest** first. For a downloaded file, choose **Inspect JSON**, review its full contents, then install. A tool author is a self-reported label. Only trust sources you recognize. A prompt can contain misleading instructions even when the file is valid.

## Worked examples

| File | What to try | Where it opens |
| --- | --- | --- |
| [One feature in 20 seconds](Bundled/feature-proof.json) | Replace the workspace example with one action in your recording. | Create |
| [A Persian opening](Bundled/persian-opening.json) | Keep the project name intact while changing the action and result. | Create |
| [Ship notes to a short](Bundled/release-brief.json) | Name a version and two verified changes. | Create |
| [Find recent releases](Bundled/release-source.json) | Ask a trusted read-only tool for three releases. [Review each step](../Documentation/Connections.md#use-a-project-source-with-codex). | AI connections |
| [Zoom into a control](Bundled/focus-control.json) | Select a shot and focus at 78% across and 21% down. Check the title and apply the proposed edit. | Local edit |
| [Narrate a walkthrough](Bundled/voice-walkthrough.json) | Pick the language, tone and one non-musical cue. Choose an actual voice in the receiving screen. | Sound studio |
| [A metric in motion](Bundled/numbers-to-motion.json) | Set a title and units. Replace illustrative numbers before rendering the chart. | Motion studio |
| [Tutorial delivery set](Bundled/clean-delivery.json) | Prepare two vertical cuts and one landscape cut without separate music beds. Check embedded audio. | Delivery |
| [Build progress dial](Bundled/build-progress.json) | Save a render job for an [independent renderer](../Examples/Progress/README.md). Import the result or add the example. | Local file |

## Write an extension

1. Duplicate the closest example. Use a unique lowercase ID starting with a letter, with optional digits and hyphens. Use that ID as the JSON filename. Change the author, defaults and summary. Avoid real user data.
2. Define up to 12 named fields. Use each field as a double-braced placeholder in the template. Only explicitly entered values participate in substitution. The app never reads project properties through placeholder names. Use a single line for each input. Choices must match the list. Numbers use a decimal point and inclusive bounds. For a local edit, put each free-text placeholder inside straight double quotes as a complete caption or heading.
3. Check the [v1 JSON schema](schema.json). The [native decoder](../Sources/ArgonStudio/ExtensionSchema.swift) also checks the 64 KB limit, byte lengths, unique field IDs, parameter ranges, substitutions and native recipe constraints. Save UTF-8 JSON with unique keys and omit optional fields that are unused.
4. Try **Inspect JSON** locally before proposing a change. Add a sample in `Extensions/Bundled/`, document its use above and run `zsh Tests/run.sh` from the repository root. Tests expand every form and prepare native edits and jobs. A new target needs a review screen and deterministic offline tests. Submit an ordinary pull request. Use [Community Prompts](../Prompts/CONTRIBUTING.md) for a single editing brief with a visual example.

The seven targets are `director`, `edit`, `reference`, `sound`, `motion`, `delivery` and `engine`. Motion tools carry validated Rust scene parameters. Delivery tools contain a static workflow. Engine tools specify a duration and a render request. Extensions cannot change application permissions, choose keys, send a provider request, approve a tool call or execute code. External renderer code lives separately and runs only when the operator chooses to run it.

For a standalone contributor check, install Python `jsonschema` 4.x and FFprobe, then run `python3 Tests/extensions.py` from the repository root. The Mac tests also check the native behavior.
