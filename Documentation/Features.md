# Argon Studio 0.2.0 feature map

The main application is the native Mac editor. Read each row for the actual scope. A connected path requires a compatible service, account or external source. A local workflow may require separately installed tools. Supported integrations can have different availability by account.

[Main guide](../README.md) · [Production workflows](UseCases.md) · [Connections](Connections.md) · [Original checklist](RequestedFeatures.txt)

**Local** runs on your computer. **Connected** uses a service or online source. **Partial** covers part of the request. **Excluded** reflects an intentional product choice.

## 1. AI Core & Agent System

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 1 | Codex App Server Integration | Connected | The installed Codex CLI handles App Server requests over stdio. The client requests read-only, temporary threads. |
| 2 | ChatGPT Authentication | Connected | Open the Codex sign-in flow and refresh account status. Eligibility and limits depend on the account. |
| 3 | Model Selection | Connected | Choose a Codex model or load compatible services' text directories. Enter a task-specific model or voice where supported. |
| 4 | AI Director | Connected | Create and revise a storyboard, stage production requests and review edits to the timeline. Local templates are also available. |
| 5 | Conversation History | Local | Search and delete stored exchanges or continue with their text as context in a fresh turn. |
| 6 | Multi-Agent System | Connected | Enable specialist delegation on supported Codex turns. Assignment and actual fan-out depend on the runtime and model. |
| 7 | MCP Integration | Connected | Ask Codex to draft arguments for a selected read-only tool. Review the call and move a chosen excerpt into the video brief. The app exposes no general write access. |
| 8 | Custom AI Instructions | Local | Save persistent creative directions with a project or brand kit and include them in planning. |
| 9 | Agent Activity Monitor | Local | History and activity show local jobs, App Server events, staged proposals and errors. External providers expose different progress detail. |
| 10 | Permission Management | Local | Project scopes, explicit request review, restricted agent tools and file pickers control the main data paths. External engines require trust. |

## 2. Creative Intelligence Library

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 11 | Editing Style Library | Local | Browse 30 editing studies, each with a silent clip, a three-beat example and a reusable direction. |
| 12 | Art Style Library | Local | Explore 22 art studies with visual plates. Match the look with original footage or a separate image service. |
| 13 | Animation Style Library | Local | Compare 12 animated studies. Advanced character animation and material simulation need dedicated production. |
| 14 | Motion Graphics Library | Local | Browse 12 motion graphics studies and make charts, counters, bars and overlays with the Rust engine. |
| 15 | Character Design Library | Local | Explore 12 original character studies. Save a reusable cast sheet and reference image. |
| 16 | Environment Design Library | Local | Compare 12 environment ideas with framing, palette and visual examples. |
| 17 | Cinematography Library | Local | Study 12 shot choices and combine the framing with a storyboard. |
| 18 | Camera Movement Library | Local | Preview camera movement techniques and set an available native move for a shot. |
| 19 | Lighting Library | Local | Inspect 12 lighting studies. The examples guide physical lighting or generation. |
| 20 | Color Grading Library | Local | Choose palette-based Rust lookup tables or a built-in treatment and adjust tone, strength and blending. |
| 21 | Typography Library | Local | Browse 12 typography studies and apply relevant title and font settings. |
| 22 | Caption Style Library | Local | Compare 12 examples and choose native caption layouts, emphasis and position. |
| 23 | Transition Library | Local | Inspect 12 transition studies and use the matching timeline controls where available. |
| 24 | Visual Effects Library | Local | Browse 12 effect studies. Use available filters, keying and motion layers or produce custom work in an external engine. |
| 25 | Storytelling Library | Local | Compare 12 narrative structures and adapt a worked example into a shot plan. |
| 26 | Content Format Library | Local | Browse 25 formats and use a production brief for one of ten common project goals. |
| 27 | Composition Library | Local | Inspect 12 composition studies with sample frames and concrete staging directions. |
| 28 | Visual Reference Gallery | Local | Explore source-linked references. Some studies illustrate the principle with separate artwork. |
| 29 | Creative Preset System | Local | Save a grade, camera move, transition, font and frame as a reusable look. Save full projects as templates. |
| 30 | Semantic Library Search | Local | Rank entries with local text matching, English sentence embeddings when available and English or Persian keyword groups. |

## 3. Creative Decision-Making

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 31 | Creative Brief Generator | Local | Turn selected source lines, audience, opening, format and ending into a structured prompt. Send it to a director for expansion. |
| 32 | Creative Direction Generator | Connected | Request three alternative directions from a connected director and save a preferred treatment. |
| 33 | Moodboard Builder | Local | Save library favorites and use reference images and brand colors alongside the project. The board is a collection. |
| 34 | Style Mixer | Local | Combine saved directions in a prompt and blend grading treatments on a shot. |
| 35 | Style Comparison | Local | Render and compare two grade treatments of the selected clip. |
| 36 | Reference Analyzer | Connected | Measure cuts, pacing, color and sound locally. Ask a visual model to explain story, animation and treatment from selected frames. Check motion in playback. |
| 37 | Creative Recommendation Engine | Local | Use the project brief to rank related library entries or ask a director to recommend a direction. |
| 38 | Visual Experimentation Lab | Local | Test alternative grades, hooks, title and framing approaches on copies of the current cut. |
| 39 | Creative Consistency Checker | Connected | Compare measured light and color changes across selected frames. Use Continuity to flag differences in original character design, props, lighting and visual direction. No biometric identity matching. |
| 40 | Audience Targeting | Local | Save audience and destination in a brand kit and use them in episode prompts. |
| 41 | Emotional Direction | Local | Describe mood and tone in the brief or project direction. Use these notes to choose a look and sound. |
| 42 | Platform Simulator | Local | Preview interface-safe framing guides. Verify the actual published layout in each destination. |
| 43 | Creative Cost Estimator | Local | Price remaining visuals, retries and voice lines. Time an export sample locally to forecast runtime and output size. Enter service rates for your plan. |

## 4. Pre-Production

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 44 | Idea Generator | Connected | Ask the brief assistant for five concepts based on the current identity and objective. |
| 45 | Content Research | Connected | Request dated sources using Codex web research. Check accuracy, access and region before using the results. |
| 46 | Script Writer | Connected | Request a timed two-column script and refine it using history. The production desk also accepts your own text. |
| 47 | Storyboard Generator | Local | Build editable shot cards from a local brief, script lines or AI output. Replace any draft stills with final footage. |
| 48 | Animatic Generator | Local | Create timed shots from script lines and media, preview a shot or render the sequence. |
| 49 | Shot List Generator | Local | Edit visual actions, keywords, timing, camera moves, grades and transitions. Export the board as JSON. |
| 50 | Scene Planner | Local | Order shots, set source in points, link files and change individual cues before creating the timeline. |
| 51 | Character Creator | Local | Draw three original poses in four palettes. Attach your own transparent artwork and save a cast sheet. An optional service can draft a new reference. |
| 52 | Character Consistency System | Local | Link exact artwork and alternate poses to shots. Save a kit, compare rendered frames, and flag color differences. Generated footage can drift and needs review. |
| 53 | Asset Requirement Planner | Connected | Ask the production assistant for a grouped source list. Unlinked shots and pending slates are flagged locally. |
| 54 | Production Plan Generator | Connected | Generate production checklists, costs, dependencies and shot planning from supplied information. Track tasks in Projects. |

## 5. Video Generation

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 55 | Programmatic Video Generation | Local | Generate and edit an independent Remotion project or make procedural scenes and overlays in Rust. |
| 56 | AI Video Generation | Connected | Use fal or Runway to submit supported video jobs, track a task ID and import eligible results. |
| 57 | AI Image Generation | Connected | Submit an image description to the fal image route or run a selected local ComfyUI workflow. |
| 58 | 2D Animation Generation | Local | Draw with nine vector tools, duplicate cels, set frame holds, review onion skins and render transparent animation or a complete shot. Save and reopen editable drawings. |
| 59 | 3D Animation Generation | Local | Export an editable Blender scene or render a trusted Blender project. The editor imports a flattened movie. |
| 60 | Hybrid Video Generation | Local | Combine real sources, rendered graphics, imported clips, captions and audio on one timeline. |
| 61 | Text-to-Video | Connected | Send text to a supported video service for a short shot. Local scripting can also assemble an edit from supplied assets. |
| 62 | Image-to-Video | Connected | Send an approved image to Runway or animate a still locally using framing and motion controls. |
| 63 | Scene Regeneration | Local | Replace an individual storyboard asset, edit a motion recipe, request another generation or regenerate one voice cue. |
| 64 | Model Manager | Local | Set up separate models, voices and API providers. Some fixed image and video tasks use dedicated endpoints. |
| 65 | Local Model Integration | Local | Submit a reviewed API workflow to an existing local ComfyUI server. Piper also supports offline speech. |

## 6. Video Editor

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 66 | Multi-Track Timeline | Local | A sequential picture track accepts overlapping graphics, captions and audio layers. Multiple independent magnetic video lanes are outside this version. |
| 67 | AI-Powered Editing | Connected | Review a structured edit plan before applying it. A local command parser handles common changes without an account. |
| 68 | Manual Editing Controls | Local | Change duration, source range, order, crop, rotation, scale and framing. Split or duplicate clips. |
| 69 | Live Preview | Local | Loop the shot, preview a 15-second run with joins or review the full cut. Opt in to hear the mix. Edits rebuild a reduced-resolution preview. |
| 70 | Scene Editor | Local | Replace a picture, find a control by name and review a close-up. Build a separate tutorial with linked arrows, captions and voice lines. |
| 71 | Layer Management | Local | Control layer order, visibility, opacity, timing, content and position. |
| 72 | Keyframe Editor | Local | Move path points and interpolate position, size, rotation and opacity with linear, smooth, ease-in, ease-out or hold curves. |
| 73 | Speed Control | Local | Set start and end speeds. The renderer adjusts video timing and source audio together. |
| 74 | Automatic Reframing | Local | Estimate a framing center from sampled imagery, review the crop or fit the whole frame for screen recordings. |
| 75 | Non-Destructive Editing | Local | Edit by reference, preserve original files and export to new destinations. |
| 76 | Undo and Redo | Local | Undo and redo editor changes. Remote submissions and provider charges cannot be reversed. |
| 77 | Version History | Local | Save snapshots, compare project summaries and restore a previous version while retaining the current spend record. |
| 78 | Code Editor | Local | Inspect and edit the generated Blender or Remotion source and parameters. Run only trusted code. |
| 79 | Reusable Components | Local | Save reusable scenes with their layers and reuse motion recipes, templates, presets and brand kits. |

## 7. Music & Audio

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 80 | Music Library | Local | Browse song metadata and manage the recordings you add to the project. The catalog contains no audio. |
| 81 | Trending Music Discovery | Connected | Review dated social chart entries, request current title research or import additional observations. Coverage is selective. |
| 82 | Music Recommendation Engine | Local | Filter song suggestions by platform and edit mood. Audition your own file before deciding. |
| 83 | Beat Detection | Local | Use Rust to analyze the waveform and estimate onsets and tempo. Check the suggested grid by ear. |
| 84 | Beat Synchronization | Local | Snap eligible shot boundaries to nearby transients while respecting available source length. |
| 85 | Sound Effects Library | Local | Audition and place twelve non-musical effects from the local Rust engine. Import your own files for other sounds. |
| 86 | AI Sound Effect Generation | Connected | Generate an effect from a description through ElevenLabs after reviewing the request and estimate. |
| 87 | AI Music Generation | Excluded | The current product direction uses real song names and user-supplied recordings. Music generation and song downloading are excluded. |
| 88 | ElevenLabs Integration | Connected | Configure an authorized voice ID and model for speech. Voice training is outside the editor. |
| 89 | Voiceover Editor | Local | Plan voice by shot, record or import narration, set delays and regenerate one cue without changing the rest. |
| 90 | Automatic Audio Ducking | Local | Automatically lower background music around a dedicated voice track. |
| 91 | Audio Mixing | Local | Adjust gain, trim, offsets, fades and roles for voice, effects and imported music. |
| 92 | Noise Reduction | Local | Apply the available FFmpeg noise reduction filter. Review speech for artifacts. |
| 93 | Audio Waveform Visualization | Local | Show calculated waveforms and transient markers for analyzed sources. |
| 94 | Music Licensing Management | Local | Record permissions, destinations, region, end date, required credit and paid use. Flag delivery conflicts and omit separate music stems in affected copies. Verify all terms yourself. |

## 8. Viral Content & Trend Intelligence

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 95 | Trend Radar | Connected | Use linked social sources or request fresh Codex research for a region and platform. No continuous feed. |
| 96 | Hook Library | Local | Browse 24 paired Persian and English openings, plus visual and sound design studies. |
| 97 | Hook Generator | Local | Generate local opening variations, request additional versions from a director or write your own. |
| 98 | Retention Editing | Local | Apply a repeatable rhythm treatment and inspect the cut. Measure its actual performance after publication. |
| 99 | Pattern Interrupt Library | Local | Browse 18 pattern interrupt studies with sample timing and three-beat examples. |
| 100 | CTA Generator | Local | Generate or edit a closing invitation for each version of a campaign. |
| 101 | Seamless Loop Creator | Local | Produce a looped version with picture and audio blending. Check the seam on the target player. |
| 102 | Competitor Content Analyzer | Connected | Compare permitted reference edits, study visible patterns and propose opening experiments. Pair these observations with public research. No account scraping or private analytics. |
| 103 | A/B Variant Generator | Local | Produce separate versions with opening graphics, closing lines, titles, covers and destination settings. |
| 104 | Trend Research History | Local | Preserve dated song observations, source links, shortlists and research conversations. Import or export metadata. |
| 105 | Performance Analytics | Local | Add observations manually or import CSV. Compare view-weighted watch time and share rate. Results are descriptive. |

## 9. Captions & Localization

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 106 | Automatic Transcription | Connected | Send the selected source audio range to OpenAI and review the returned transcript. |
| 107 | Automatic Subtitles | Connected | Request timed subtitles through transcription or import a timed SRT locally. |
| 108 | Word-Level Captions | Local | Highlight words with supplied word timings. Multi-word cues use estimated spacing unless actual word timings are available. |
| 109 | Multilingual Translation | Connected | Translate ordered caption tracks, review the result and retain the source text. Use a writing task for scripts. |
| 110 | AI Dubbing | Connected | Translate and voice selected lines with a compatible speech engine. User-provided translated lines can also be synthesized offline. |
| 111 | RTL Language Support | Local | Render Persian and Arabic text using native text shaping. Check mixed-direction names, punctuation and the chosen font. |
| 112 | Accessibility Checker | Local | Check timing, measured placement, estimated contrast and repeated light or red changes. Fit captions to platform guides. Human review remains essential. |

## 10. Projects & Brand Management

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 113 | Project Manager | Local | Create, search, duplicate, reopen, archive and restore projects in the local workspace. |
| 114 | Brand Kits | Local | Save logo references, palettes, fonts, voice guidance and creative rules for reuse. Keep source files available. |
| 115 | Brand Memory | Local | Reuse identity, audience, style and instructions across episodes. A new episode clears source selections and account permissions. |
| 116 | Asset Manager | Local | Manage imported files, tags, notes, fonts, reusable assets and relinking in the media tools. |
| 117 | Template Manager | Local | Capture an editable project template and start a fresh copy. |
| 118 | Content Calendar | Local | Schedule a project or task locally and browse calendar entries. Posting is manual. |
| 119 | Project Dashboard | Local | Review project status, versions and outstanding production tasks in the project workspace. |
| 120 | Project Import and Export | Local | Save project documents or copy a self-contained portable folder with media and applicable credits. |
| 121 | Local Storage | Local | Use the local SQLite workspace, media files and settings without a cloud storage account. |
| 122 | Automatic Saving and Recovery | Local | Debounced saving, recovery on launch and named versions preserve local work. Back up source media separately. |

## 11. Rendering & Export

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 123 | Remotion Integration | Local | Use the trusted project CLI to render a muted Remotion composition and return it to the editor. |
| 124 | FFmpeg Integration | Local | Probe, trim, process, mix, encode and review media with FFmpeg and FFprobe installed locally. |
| 125 | Blender Integration | Local | Render a trusted Blender project to an image sequence and import the encoded result. |
| 126 | Render Queue | Local | Queue export snapshots and manage pending jobs in the app. |
| 127 | Background Rendering | Local | Edit while the queue renders. Keep Studio open until the queue finishes. |
| 128 | Hardware Acceleration | Local | Select VideoToolbox on supported Macs. The encoder may fall back to software. |
| 129 | Batch Export | Local | Combine variants with multiple destinations and process them in the export queue. |
| 130 | Platform Export Presets | Local | Select framing presets for Reels, TikTok, Shorts, YouTube, the Instagram feed and X. Confirm current publishing rules. |
| 131 | Multi-Resolution Export | Local | Choose four frame shapes, multiple frame rates and short-edge settings up to 2160 pixels. |
| 132 | Thumbnail Generator | Local | Export cover images from different points in the video and compare version-specific cover text. |
| 133 | Quality Control | Local | Check missing media, duration, draft placeholders, caption issues, sampled image changes and decoded audio peaks. |

## 12. Desktop & System

| # | Capability | Path | What to expect |
| --- | --- | --- | --- |
| 134 | Cross-Platform Desktop Application | Partial | The Mac editor and Windows companion share Rust, editable screen insets, linked artwork, timing and the project format. Advanced panels and render fidelity differ. |
| 135 | Dependency Manager | Local | Find locally installed media and AI tools and configure executable paths. Dependencies are installed separately. |
| 136 | API Provider Manager | Local | Store API keys in the macOS Keychain, select project permissions and review each operation. |
| 137 | Usage Monitor | Connected | Review per-project request status, reservations, reported tokens and OpenRouter credits. Refresh available Codex, OpenRouter key and ElevenLabs plan counters. CSV export stays local. |
| 138 | Resource Monitor | Local | Inspect current CPU, memory, disk and supported GPU information. Availability depends on the machine. |
| 139 | Local Database | Local | SQLite stores workspace records, version history, brand data and conversations. Media, preferences and creative indexes use separate stores. |
| 140 | Plugin System | Local | Install or duplicate data-only extensions for seven native routes. Export a render job for your own engine and import the resulting clip. Studio never loads executable plug-ins. |
| 141 | Keyboard Shortcuts | Local | Use Mac menu shortcuts for project, editing and production tools. |
| 142 | Customizable Workspace | Local | Swap side panels, change their widths, move the timeline, set zoom and save named layouts. Choose a layout to open on launch. |
| 143 | Automation Workflows | Local | Save an ordered recipe with grading, framing, beat, caption, mix or logo steps. Run it across several delivery formats. |
