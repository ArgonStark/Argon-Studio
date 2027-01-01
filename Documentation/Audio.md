# Voice and sound in a real project

A director writes a cue sheet. A speech engine renders the lines you approve. The editor places each clip at the start of its shot plus an offset. The local planner, voices, effects and mix can run without a provider key.

![Timing a short feature demonstration](Images/sound.jpg)

## A first pass

1. Start with a cut. If you are using a screen recording or interview, listen to the source first. Leave speech generation off to preserve the speaker.
2. Open **Sound studio**. Use the local planner or a connected director. Ask for a few concrete cues. For example, “Keep the first two seconds quiet, read only the final caption and add a soft tap at the saved state.” A connected director can interpret this instruction. The local planner follows the selected cue types, supplied text and available effects.
3. Inspect the actual script, shot, offset, effect duration and gain. Switch off unwanted rows. A draft is separate from the audio already on the timeline.
4. Choose a voice below and place the approved cues. Listen in context. **Regenerate a single line** after changing a pronunciation or voice. A new take for the same cue replaces that placement. The previous file remains in the media bin.
5. Adjust levels and offset using the mix controls without paying for new takes. Check for overlap after moving or trimming a shot. Review the final export for audible speech and comfortable peaks.

## Choose a voice

| Option | Setup | What leaves your computer |
| --- | --- | --- |
| Mac voice | Select a voice installed on this Mac. Set its rate. | Studio invokes the local `say` tool. |
| Piper | Choose a trusted executable and matching ONNX voice with its JSON config. | Local processing after installation. |
| OpenRouter | Enable the provider, load the speech directory, select a model and enter a compatible voice ID and format. | The selected text and voice settings go to the provider. [Speech API](https://openrouter.ai/docs/guides/overview/multimodal/tts) |
| ElevenLabs | Set an authorized voice ID and speech model in AI connections. | Text and voice settings. [Provider documentation](https://elevenlabs.io/docs/overview/capabilities/text-to-speech) |
| Fish Audio | Enter the model and permitted voice reference in AI connections. | Text and voice settings. [Provider documentation](https://docs.fish.audio/) |
| OpenAI Realtime | Set an available voice and compatible Realtime model in Sound studio. | The reviewed text is sent over a WebSocket. This mode receives generated speech. It does not stream your microphone. [Speech guidance](https://developers.openai.com/api/docs/guides/text-to-speech/) |

Verify the service's current account, language and model availability. For a remote take, set a per-line estimate. Studio checks project authorization and remaining budget at submission. The estimate is recorded for each attempt. A request that times out may still be billed. Check with the provider before retrying.

Use only voices you have permission to use. Disclose synthetic narration. Listen to every take for omissions, unintended additions, product names, numbers and changes of meaning. The fit option speeds up a slightly long line by up to 25%. Shorten or re-record an overlong sentence.

### Optional offline Persian voice

The following script installs a separate Piper environment for the current user. It requires `uv`, an existing Python 3.12 and a network connection. Inspect the script and [model card](https://huggingface.co/rhasspy/piper-voices/blob/main/fa/fa_IR/amir/medium/MODEL_CARD) first. It checks the downloaded ONNX and JSON against pinned SHA-256 digests. The voice weights and Python environment are separate from the app and the repository.

```sh
zsh Tools/setup-voice.sh
```

Reopen Studio. Select **Piper** in Sound studio. The default directory is `~/Library/Application Support/Argon Studio/VoiceTools`. You can also point Studio at an existing installation. Review pronunciation on short lines before rendering an episode.

For other languages, check the voice's language support independently of caption rendering. Create a version, translate timed text in the language tools, review the translation, then send the accepted lines to Sound studio. Keep the original audio available for comparison.

## Monitor edits on the timeline

Turn on **Live** above the viewer and choose **Shot**, **Sequence** or **Full cut**. The first two modes start at the selected shot and preview up to 8 or 15 seconds respectively. Select the speaker icon to include the mix. Studio renders a smaller proxy after changes, so a long timeline or a complex effect can take time. Full cut includes all joins. Check the final export at full size.

## Deliver to more than one platform

In the mixer's **Planned music use**, enter the destination, target region and whether the placement is paid. For each separate music track, open **Recording permissions**. Record what you verified about this particular recording, including the outlets, regions, end date and any required credit. An asterisk in regions means all regions. Use the same region codes on the license and the target.

The checks compare your entries to the intended delivery. They do not obtain permission. An export warning lets you return to editing, keep a mix you have reviewed or omit music tracks only from flagged copies. The **Omit music tracks** step in a workflow leaves out separate music tracks on every output. Speech, effects and any sound already in your source clips remain. Check the actual audio before publishing. Track source notes and attribution can appear in Credits.txt. Keep private contracts and contact details elsewhere.

## Sound effects, source audio and music

- Preview the twelve local, non-musical Rust effects or use the separately enabled [ElevenLabs sound effect service](https://elevenlabs.io/docs/api-reference/text-to-sound-effects/convert). Remote effects use a separate per-effect estimate. Check the descriptions before submission.
- Record your own voice from the capture controls after granting microphone access. Avoid recording private meetings or people without permission.
- Music discovery gives titles, artists, dates and sources. A chart entry is a lead to check. Bring a file you have permission to use. Record its license, region, destination, attribution and expiry. A music cue adjusts a track that is already on the timeline.
- Analyze the imported track for a waveform and beat grid. Check the detected accents before snapping cuts. Use ducking to lower music during narration. Keep a version without platform-specific music when delivering to multiple platforms.

[How integrations handle project data](Connections.md) · [Return to the guide](../README.md)


## Two local voices in one lesson

In Sound studio, choose **Mac voice** or **Piper** on individual lines. A local selection stays in the editable project and overrides the current provider for that line, including cost and request routing. Other lines use the provider shown in **Default**. Only a reviewed remote request can use a connected account.

For an English and Persian lesson, configure an English Mac voice and a Persian Piper model. Choose **Assign local voices** to route unassigned Latin lines to Mac and Persian-script lines to Piper. This uses the alphabet, so it cannot identify a language. Check assignments, especially names. Mixed or unrecognized lines are deselected until you choose a voice and re-enable them. Screen cut has a **Mac + Piper** option with a per-line picker.

Try the [coffee lesson](../Examples/CafeLesson/brief.json) in the [Codex workflow](../Skills/argon-studio/references/jobs.md). Its five voice lines leave a silent turn for the viewer. Plan the lines on any Mac and select voices later, or use both configured engines.

```zsh
studio="outputs/Argon Studio.app/Contents/MacOS/ArgonStudio"
"$studio" --studio create Examples/CafeLesson/brief.json cafe-draft --edge 540
"$studio" --studio render cafe-draft/Project.argon cafe-lesson --voice mixed --edge 1080
```
