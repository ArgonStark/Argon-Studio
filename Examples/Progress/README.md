# Build progress dial

[Watch the three-second sample](example.mp4) · [Inspect the job](job.json) · [Inspect the form](../../Extensions/Bundled/build-progress.json)

The example shows a fictional 72% milestone. It produces a silent MP4. Enter a measured value before using it in a project.

1. Open **Library → Extensions → Build progress dial** on the Mac. Choose a short printable English label of up to 36 ASCII characters for the demo font, a percentage and an accent. Choose the output size. Review the JSON before saving it.
2. Review [render.py](render.py). Use a local Python 3.10+ environment with Pillow and FFmpeg on PATH. The example renderer is independent of Studio and has the usual access of a process on your computer.
3. From this folder, render the sample with the commands below. Substitute your own saved job for `job.json` and use a fresh output filename. You can reuse the Python environment described in the [companion guide](../../Desktop/README.md).

```sh
python3 -m pip install 'Pillow>=11.3,<14'
python3 render.py job.json Preview.mp4
```

Choose **Import result** to add the rendered clip to your cut. **Add sample to cut** loads the bundled silent preview without running Python.

## Adapter contract

A version 1 job contains exactly the version, extension ID, expanded brief, string parameters, width, height, frame rate and duration in seconds. It excludes source files, absolute paths and project metadata unless you explicitly type them into a field. Treat the brief and parameters as untrusted data. Never interpolate them into a shell command. Validate the supported extension ID and ranges, supply a separate output path and write an image or video that Studio can import. Other renderers can use their own language and implementation. Studio does not execute downloaded code or read a return path from a manifest.
