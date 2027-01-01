# Keep a character consistent across episodes

Use a familiar guide to introduce a release, point out a control and celebrate the finished task. The same approach works for a hand-drawn product logo, a set of original stickers or a recurring presenter illustration.

## Make a guide

![Character creator with the three transparent poses](Images/guide.jpg)

1. Open the project menu and choose **Characters and continuity**. Give the guide a name and choose one of four palettes. **Create three poses** draws the wave, point and celebration PNGs locally. You can also choose **New character** and attach your own image with **Add reference** or **From project**. Transparent PNGs keep the original screen visible.
2. Put the things that should stay fixed in the character card. Describe shape, colors, clothes, props and gestures. Include a six-digit hex value like `#72E8B6` if you want to check a particular color. Add extra poses from the project's image assets.
3. Open **Continuity**. Choose a pose, where it goes, the size and the shots. Link the pose. Repeat on a different selection to give the guide a different expression.
4. Choose **Editor → Layers** to tune position, opacity and keyframes. Linked artwork covers the whole shot. A split or duplicate carries the artwork. A reorder moves it with the shot. **Detach** keeps the visible layer and makes its timing independent.
5. Choose **Save kit** to use this cast in a new episode. A saved scene carries the linked character and other poses. A portable folder includes its images. Local kit records still rely on local media, so keep a portable copy before moving or deleting files.

Replacing an existing pose through **Link** also replaces that layer's movement and placement. Check the affected shots in the confirmation and use Undo if needed. **Unlink and remove** clears the selected artwork layers.

## Check the actual cut

![A reference drawing and three frames from the current edit](Images/continuity.jpg)

Choose one to eleven shots. Move **Shot position** to sample a point within each shot. Choose **Render frames**. Check the local preview at a larger size by selecting it. Check the start, middle and end separately when an object moves. **Save sheet** exports the current reference and composed frames as a JPEG.

The Rust engine counts pixels near up to six unique hex colors from the wardrobe, silhouette and project palette. It uses a 96 × 54 thumbnail and a distance of 44 in RGB. A color that covers at least 0.4% of the reference and less than 0.018% of a shot gets a review flag. The entire picture counts, including backgrounds and captions. Compression, pose and size can change the result. Matching colors cannot establish identity. A clean sheet still needs visual review.

## Optional model work

- **Storyboard prompt** uses your written notes. **Draft reference image** stages a new illustration request. Verify a generated reference before attaching it.
- For visual feedback, select **AI review** on specific frames. Inspect the reference, selected JPEGs and text. Check the service and estimate before sending. Private screen content in a selected frame will be visible to that service.
- **Prepare Runway animation** fits the entire pose on a dark backing at 720 × 1280 for vertical 9:16 or 1280 × 720 otherwise. Inspect the JPEG and the gesture prompt. Sending requires an enabled connection and a separate approval. Keep the linked PNG when you need exact artwork. A generated animation can change outlines, colors or expression.

## Reproduce the five-shot example

On a Mac with the build prerequisites, use the following commands from the repository root.

```sh
zsh Tools/guide.sh
zsh Tools/guide.sh --full --english --narrate
```

The first command renders a small Persian-captioned movie with local effects and editable speech cues. The second adds a local English voice and renders at 1080 × 1920. Use `--full --narrate` with the [Persian Piper setup](Audio.md) for synthetic Persian narration. The script writes a fresh project, SRT, contact sheet and twelve transparent poses under `work/guide-film/Sprig-…`. The latest movies are `Proof.mp4` and `Meet-Sprig.mp4`. Review pronunciation and timing before publishing. No remote generation key or song is used.
