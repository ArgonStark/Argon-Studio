# Making content for a project

Start with an outcome for the viewer. Save the product name, audience, visual identity, tone, approved vocabulary and voice preference in a brand kit. Put the change, example, sources and next step for **this episode** in the project brief. A new episode should carry the identity forward and start with a clean timeline, permissions and spend.

## What each workflow needs

| Goal | Start with | Picture and editing | Sound | Review and handoff |
| --- | --- | --- | --- | --- |
| Launch a project | Problem, one genuine outcome and a short action | Show the outcome first, establish the problem, demonstrate one step and return to the outcome | A concise voice line per idea, with one accent on the reveal | Check every promise against the actual product. Compare two openings. |
| Show a feature | A clean recording and a before/after state | Hold the important control, keep the cursor visible, show the changed state | Keep existing speech by default. Add a light tap at the action. | Check every label on a small screen. Save a vertical cut and a support version. |
| Teach a workflow | A task, a sequence of verified steps and a result | Follow the actual order. Keep one action per shot. Give the result time to register. | Spoken instructions or existing voice, with separate subtitles | Replay on mute. A viewer should still be able to repeat the task. |
| Share progress | Last session's state, today's change and the next milestone | Keep the before and after equally framed. End with an honest open question. | First-person account or the recorded room sound | Remove private names and unreleased details. Add the next follow-up to the calendar. |
| Explain a release | A short list of shipped changes | Pair every item with proof and a clear path to find it | Brief narration. Avoid competing effects. | Confirm availability and version. Draft the post and a thumbnail. |
| Compare two approaches | Matched evidence for both cases and the same test conditions | Keep framing, duration and labels comparable | One voice across both sides, one transition accent | Avoid invented percentages, testimonials and timings. |
| Repurpose an interview | A permitted recording, transcript and quote boundaries | Cut at sentence boundaries. Keep speaker context and full meaning. | Preserve the speaker. No synthetic replacement by default. | Review the transcript, quote attribution and the cut in context. |
| Make a mini documentary | A question, sources and a clear ending | Search for missing illustrative shots only when requested. Retain source credits. | Space out voice lines and add subtle location effects | Verify facts, dates, geography and each asset license. Include attribution. |
| Create without a camera | A short script, original artwork or measured values | Build scenes with the motion engine, brand colors and real values | Time narration to the animation or keep a silent design | Watch at full speed. Check whether the message survives without sound. |
| Localize an existing edit | A finished cut with timed dialogue or subtitles | Keep the picture locked while reviewing each translation | Pick a voice for the target language and check long lines individually | Keep the original cut. Check names, RTL layout, audio overlap and clipping. |

## A repeatable session

1. Create a project. Open **Projects → Brand kits** to apply an existing identity or save a new one. Leave data you cannot disclose out of external prompts.
2. In **Create**, choose **Project content**. Select the use case. Use **From notes** to choose lines from a local README or release document. Review the excerpt, add concrete facts and a viewer action, then review the proposed shots. Use **Use my media** for private product screens.
3. Import approved recordings, images and audio. Use a board as a plan until each placeholder has a real source. Keep repeated uses of one recording on different time ranges.
4. Build a timeline. Check aspect, framing and caption readability before paying for new media.
5. In **Sound studio** plan narration and non-musical effects. Review words, timing, service, cost, accent and original dialogue. Leave silence where the picture already explains the action. Import a music file separately when you have the appropriate rights.
6. Preview the full mix and check the exported movie. Save a version before trying other openings. Export the chosen formats, captions, credits, cover images and post copy.
7. Record views, shares and watch time for each version. Use the results to choose what to test in the next episode.

## First cut with the built-in tutorial

Choose **Create → Open tutorial** to open an independent, editable six-shot project. You can start with an English or Persian script and quiet clicks. The narration choices use the Mac speech engine for English or your selected local Piper model for Persian. No key is required. The same choices are in the project menu. The images are from this app's demo session and show no customer data.

1. Select the first shot. In **Inspector → Replace**, choose a screenshot or a screen recording you own. Use the source range controls to choose the moment. Replacing one shot leaves other uses of the file intact.
2. Under **Screen detail**, click a control in the picture, set zoom, then write a short heading. The full screen and magnified area use the same frame. Drag the target to adjust it. This layout takes over framing and camera moves while active. Disable it for a normal shot.
3. Choose **Pointer** to add a short click or arrow. The pointer follows the focus and the shot as you change framing or order. Editing the pointer by hand in Drawing makes it independent. Use **Apply layout to all** for a sequence of screens. Recheck headings and the target on each screen.
4. Replace the caption and voice line for each shot. In **Sound studio**, select the lines you want to replace. A local voice works offline after installation. Review online estimates before generation. Replay the full mix after changing the timing.
5. Switch **Live** to the entire cut with audio, preview the destination controls and check the resulting export. Use **Save as** or make a portable copy to keep a reusable tutorial.

The sample lasts 24 seconds. To render a new example from source, run `zsh Tools/tutorial.sh` on the Mac. Add `--speak` for English or `--fa` with local Piper configured. Review the draft, then repeat with the same language and `--reuse --full` to export the approved project at 1080 × 1920 without generating new voices. Results remain in `work/tutorial`.

For your own material, use [Screen cut](ScreenCut.md) to turn a linked storyboard into a new tutorial, match control names in the original pictures and produce a first cut with local sound.

## Quick edits on your Mac

In **Editor → Codex**, select **Plan edit**, describe a change and choose **Local edit**. Each line can address the selected shot, a numbered shot, the first or last shot or all shots. The numbers refer to the original timeline in this request. Use a new line for each target. Actions that change order need their own line.

```text
All shots, 3 seconds, 9:16, 30 fps, mute source
Shot 2, screen detail, focus 75% 30%, zoom 3x, heading "Open the menu"
First shot, warm, slow push, fade
Last shot, caption "Try it on your next project"
Move shot 2 to 1
```

```text
شات ۲، ۳٫۵ ثانیه، رنگ گرم، تمرکز ۶۰٪ ۲۰٪، زوم ۴
شات ۱، زیرنویس «با سه تصویر شروع کن»
```

Use **Apply to timeline** after inspecting the recognized changes. This local parser covers common edits and can miss parts of an open-ended direction. **Review** sends a request to the selected model after confirmation. Source gain changes only the original clip audio. Independent narration and music keep their own levels. Reordering moves attached cues and deleting a shot removes those cues from the timeline. Their media stays available. A duplicate copies the picture settings, shot caption and [linked character artwork](Continuity.md). Transient sound cues stay with the original shot. Timed subtitles keep their positions. Use Undo if the result needs another pass.

## Preparation matters

Screen recordings should use a demonstration account and test data. Hide notifications, keys, file paths and customer information before recording. Match the product state to the release being discussed. When showing a real person's words, use an authorized recording and preserve its meaning. Check voice, footage and song rights for each destination before publishing.

A portable project includes source material. Hand a collaborator only the files they need and have permission to use. Review the media bin, saved prompts and brief before sharing. For a public example use fresh synthetic data and a clean project.

## Check the cut before posting

In **Production desk → Quality**, review warnings and use the caption fit action for a first pass. The destination determines the approximate margins. **Editor → Viewfinder** can show the guide and switch formats. When the format has no named destination the app uses a default guide. Check controls on the destination device as placements change. Fitting captions can adjust the width, height position and backing. It preserves text and timing. Review these changes and undo as needed.

**Render preview and check for picture and audio issues** runs a local inspection. The same type of report accompanies an export. Check the time ranges in the notes. Important dialogue and sounds should make sense with the volume off. See the [W3C guidance on prerecorded captions](https://www.w3.org/WAI/WCAG22/Understanding/captions-prerecorded.html).

- The editor measures caption layouts using the same drawing code as the renderer. The layout pass checks up to 250 cues in the desk and 1,500 in a file report. It estimates contrast against a backing over white or RGB samples above and below the text. For an uncovered cue, the lower tenth percentile of those samples is compared to a 4.5∶1 review target from the [W3C contrast guidance](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html). This is an approximation. It cannot recover every background pixel hidden behind a glyph.
- The Rust engine checks SDR thumbnails at the output frame rate. It flags repeated light and saturated-red changes across at least a tenth of the thumbnail within a rolling second. Review the preceding second at each timestamp. Recut abrupt effects before sharing. This heuristic does not account for every change in a small region, HDR, the viewing angle or all conditions in the [W3C flash guidance](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html). A clean report cannot certify safety.
- Playback speed, cuts, overlapping dialogue and audio levels still need an editorial review. Verify captions in the actual platform player when you deliver them as a separate file.
