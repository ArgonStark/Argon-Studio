# Editable projects

The examples work without a provider key or access to your own media. The two Mac examples use captions, local effects and optional narration. The independent renderer and engine studies are silent.

## Mac app and Codex

Run [the screen demo](ScreenCut/brief.json) with the built app's sample command. It copies two real screenshots into a job folder and focuses on three controls. The [coffee lesson](CafeLesson/brief.json) uses local study images and alternates English and Persian speech with a pause. See [the CLI reference](../Skills/argon-studio/references/jobs.md) and [two local voices](../Documentation/Audio.md#two-local-voices-in-one-lesson). The default plan leaves speech as timed text.

## External engines

Use the examples as independent projects, or open **Production desk → Engines**
in Argon Studio to export fresh ones from the current project.

## Build progress · independent renderer

Use [the progress example](Progress/README.md) to implement a JSON render adapter in another language. The app can export a job and import the resulting MP4. The sample runs outside the editor.

## Orbit · Blender

Open the supplied Studio.blend if available, or run this command from Blender's
example directory with Blender 5 on your PATH.

```sh
blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python studio.py -- scene.json Studio.blend
```

Open Studio.blend to change the geometry, materials, keyframes and camera. The
example loops once in 96 frames at 24 fps. To import the result in Argon Studio,
choose **Blender animation**, set the source frame rate to 24 and choose your
trusted .blend. The camera and settings are editable in Blender. The imported
clip is a flattened video. On macOS you can use
`/Applications/Blender.app/Contents/MacOS/Blender` in place of `blender`.

## Motion notes · Remotion

Open the Remotion directory. Review package.json and the lockfile before
installation. With Node 22 or newer and npm, run the following commands.

```sh
npm ci
npm start
```

Edit story.json for the scene copy, color, duration, fps and aspect ratio.
Edit index.jsx for the layout and animation. To render, run `npm run render`
or use **Remotion composition** in Argon Studio with index.jsx and the ID
`Story`. The renderer may fetch a browser binary. The included video preview
was rendered at half resolution.

Tools and dependencies retain their own terms. Check the
[Remotion license](https://www.remotion.dev/license) for your use case.
Use only trusted project code. These processes can access files on your system.
