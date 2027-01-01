# From a prompt to a screen tutorial

Use this when a viewer needs to find a real control. Start from approved screenshots or recordings in the same project. For a video with original dialogue, keep the source audio. Screen cut leaves the previous timeline in its own project.

![A control found on a screen with its actual inset and a voice line](Images/screen-cut.jpg)

## One shot per line

1. Import the screens in playback order. Select the destination format and open **Create**. Select **On device** and **Use my media**. Use a new line for each step and one quoted control per line.
2. Choose **Create storyboard**. Check every caption, duration and source. Use the shot controls to link or replace any missing pictures. A recording can cover multiple shots with different in points.
3. Once every shot has a real source, choose **Screen cut → Find quoted labels**. The local text reader searches for complete labels. If a label is missing or repeated, select the correct row or click the source picture. **Full screen** leaves out the detail. Check the zoom with the actual inset.
4. Edit headings, captions and voice lines. Pick a pointer and optionally add a quiet tap to each focused shot. Keep each voice line short. **Extend stills to fit speech** can make an image shot longer. It never stretches a recording to cover a long line.
5. Choose **Build new project**. Check the cut in **Live**. Play the audio before delivery and review the final mix on headphones and a phone. Save a portable copy for another editor.

Example for the two screens in [the character walkthrough](Continuity.md). Use the second image twice.

```text
Choose “Create three poses” to make the guide.
Choose “Link to 3 shots” to reuse it.
Select “Render frames” to compare the cut.
```

A caption can be in a different language from the control.

```text
برای شروع «Create three poses» رو بزن.
حالا «Link to 3 shots» رو انتخاب کن.
با «Render frames» نتیجه رو ببین.
```

## Plan with a director

For a connected model, first review [what it can see](UsingFootage.md). Point the director to the specific numbered images or recording times you approve. A suitable brief is

> Make a vertical tutorial using only the three attached screens, in order. Each title should be under five words. Give each shot a short Persian caption and one natural spoken line. In focusLabel, use the exact English button text visible in that screen. Leave it empty when uncertain. No invented UI, no stock footage and no music.

Check every proposed label. A model may suggest the wrong action. A successful text match only finds a label. It cannot verify what the control does.

## Voice choices

- **No narration** leaves new speech out. Under **Keep source audio**, voices already in the recording still play.
- **Prepare voice cues** keeps editable lines for the Sound studio. Choose a provider, review costs and generate the lines when ready.
- **Mac voice** and **Piper** use the selected local voice. [Set up speech](Audio.md) before starting the cut. Check for overlapping recorded speech when leaving source audio enabled.

Screen cut uses stationary framing and optional taps. Use the standard timeline and Sound studio for custom effects, music or another movement. The new project uses the selected storyboard sources, brand kit and clip audio settings. It has no project permissions or prior spending. Past audio tracks, timed subtitles, graphic layers and alternate cuts stay with the original project.

## Change just one focus point

In **Editor → Inspector**, enable **Screen detail** and choose **Find a control by name**. Search or click in the frame. Review the inset before choosing **Use focus**. For recordings, park on a frame where the label is readable. A detail stays fixed throughout that shot. Split a moving sequence into several shots or use layer keyframes.

Text recognition and label matching run on the Mac. The detected label list stays in the temporary review window. Typed or director-supplied control names, visible text in screenshots and words in your brief may be part of the saved project. Check all pictures before sending to a model or sharing a portable folder.
