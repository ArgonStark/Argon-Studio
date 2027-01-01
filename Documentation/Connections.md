# Connections and project data

Studio starts with local tools. The Mac app has separate controls for service credentials, permission in each project and review of specific requests.

## Build a project brief

Use **Create → Project content → From notes** to select a UTF-8 README, Markdown file or plain text file up to 2 MB. Pick individual lines in the local preview and edit the excerpt. The picker skips common sensitive patterns, fenced code and front matter. Inspect the words yourself. No automatic filter finds every private detail. Only the excerpt is added to the brief.

For a project with several assets, choose the permitted visuals in source order. With no explicit selection, the brief uses imported visuals other than the logo. New episode briefs describe them by number, type and length. Enable **Include filenames in AI briefs** if the names are informative and safe. A general Create request outside a project brief includes media names. **Review director request** shows the full storyboard prompt, including the project directions, selected references and any draft being revised.

### Optional image input

[Review source frames](UsingFootage.md) to select up to 12 JPEGs, 8 MB total. Apple Vision text detection runs locally when requested. Only selected re-encoded stills are eligible for an image request. The text detected locally is excluded from the request, though visible text is readable from the image itself. A dedicated review sends its displayed prompt with source numbers, timestamps, approximate color and exposure measurements, and the chosen frames. An attachment to a storyboard instead goes with the displayed storyboard brief. No audio or original recording is attached by either action. Changing provider discards the attachment.

Choose an image-capable model. Codex receives temporary local inputs through [App Server](https://developers.openai.com/codex/app-server/). A frame request uses an isolated turn with external tools and web research disabled. Direct API routes use image content blocks for [OpenRouter](https://openrouter.ai/docs/guides/overview/multimodal/image-understanding), [OpenAI](https://developers.openai.com/api/docs/guides/images-vision/), [Anthropic](https://platform.claude.com/docs/en/build-with-claude/vision), [Google AI](https://ai.google.dev/api/generate-content), and a compatible custom HTTPS chat endpoint. Actual provider fees and model limits vary. Include image input in your estimate.

## Pick a route

| Service | Supported use in the Mac client | Setup and scope |
| --- | --- | --- |
| [Codex App Server](https://developers.openai.com/codex/app-server/) | Direct, draft, plan edits, research, propose provider work | Select the installed Codex binary and sign in. The CLI handles the account. Account capacity depends on access. |
| [OpenRouter](https://openrouter.ai/docs/api_reference/models) | Text planning and writing, model discovery, speech | Enter a key and text model. Select a separate speech model and voice in Sound studio. |
| [OpenAI](https://developers.openai.com/api/) | Text planning, writing, transcription, word timings, Realtime narration | This API connection is separate from the Codex account. Transcription sends the chosen audio segment. |
| [Anthropic](https://docs.anthropic.com/) and [Google AI](https://ai.google.dev/gemini-api/docs) | Text planning, writing and model discovery | Choose a compatible model. Large structured plans can exceed output limits. |
| [ElevenLabs](https://elevenlabs.io/docs) and [Fish Audio](https://docs.fish.audio/) | Speech, plus non-musical effects with ElevenLabs | Use a permitted voice. See [sound setup](Audio.md). |
| [fal](https://fal.ai/models) | FLUX image and Kling video tasks | The current client has fixed queue routes for these two operations. |
| [Runway](https://docs.dev.runwayml.com/guides/using-the-api/) | Text-to-video and image-to-video | Choose a supported model. Image-to-video sends a cropped JPEG of a selected timeline still or the fitted [character pose](Continuity.md) prepared in Continuity. Check the prompt and selected input before approving. |
| Custom API | OpenAI-compatible chat | Supply an exact HTTPS chat endpoint, its own key and a compatible model identifier. The Keychain entry is tied to the endpoint. |
| ComfyUI | Local API workflow | Start your trusted server at `127.0.0.1:8188`. Select a reviewed API-format workflow in the engine tools. Installed nodes can have their own file and network access. |

A model directory lists possibilities. Confirm that a model supports the task, expected parameters and selected output type. A saved key indicates local storage. A service test or directory request, where supported, checks access but does not validate a complete generation.

## Project costs and usage

Open **AI connections → Usage & forecast**. The three tabs answer different questions.

- **Project requests** shows local reservations and responses for this project on this Mac. It records an estimate and an unconfirmed entry atomically before attempting an approved external API operation. A reply and any available numeric usage update the same row. An interrupted call keeps the estimate. Check the provider before you retry. An empty field in the CSV means the service did not supply that number. The request log contains service names, task categories, dates, status, character counts and numeric usage. It excludes prompts, credentials and file paths. It stays in the local workspace database. Older projects can have reservations from before this log existed.
- **Accounts** can refresh Codex account limits, [OpenRouter key counters](https://openrouter.ai/docs/api_reference/limits) and [ElevenLabs subscription counters](https://elevenlabs.io/docs/api-reference/user/subscription/get). The scope depends on the provider. The key cap and the account credit balance are different numbers. A key can be used by multiple projects. Refresh requires metadata access on the key. These snapshots stay in memory.
- **Forecast** counts unassigned production visuals and pending sound cues. Change counts for a hybrid production, price each request and choose how many visual takes to budget for. Zero prices are visible for review. **Time selected shot** renders up to eight seconds on this Mac with the current output settings. The estimate scales that sample to one full export. Other scenes, codecs and machine load can change the result. No provider is called. These planning figures are temporary.

For example, four images at $0.08 each and two clips at $0.90 each with two attempts per visual would cost an estimated $4.24 before speech and other services. These are illustrative prices. Set them from your own account. A forecast does not change the spending limit.

When available, chat usage comes from [OpenRouter accounting](https://openrouter.ai/docs/guides/guides/usage-accounting), [OpenAI](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create), [Anthropic](https://platform.claude.com/docs/en/api/messages/create), [Gemini](https://ai.google.dev/api/generate-content) or a compatible response. [Realtime](https://developers.openai.com/api/reference/resources/realtime/server-events) can report usage in the final response event. Token conventions vary by service. Credits are recorded only for OpenRouter when reported. Billing and adjustments stay with the service. Review the local estimates against your statement. Codex uses its own account limits. Metadata checks and local operations are outside the request table.

## Review and execution

- **Codex.** The app uses a temporary working directory and requests read-only ephemeral threads. Normal and production turns use an isolated set of tools. Optional research and team requests depend on the installed runtime and settings. History stores text locally. Continuing an exchange supplies its context to a new turn.
- **Provider handoff.** Enable the target services in the current project and use **Plan production**. Codex can stage a prompt, service, action and target shot. Select **Prepare**, review it, then explicitly run the operation. No service key is included in the staged request.
- **MCP.** Tool availability comes from your Codex environment. Only use trusted servers. The read-only and destructive hints are declarations from those servers. [Review each call](#use-a-project-source-with-codex).
- **Costs.** Record a project budget and estimate each request. Available token rates can suggest a text estimate. Charges in Studio are reservations and can differ from provider billing. Stopping local polling can leave an active remote job. Keep the service task ID and check before resubmitting.
- **Footage.** Choose **Use my media**, **Find footage** to review candidates or **Find & import** to download eligible matches. Search terms go to Wikimedia Commons. Automatic imports are limited to 64 MB per clip and 240 MB per run. Inspect the license, actual content and credit on each source page. A search may find nothing.
- **Prompts.** Sync reads a selected public GitHub repository, resolves its revision and validates sample checksums. It downloads examples on demand. The included catalog works offline. Contributions are saved as local files until you choose to share them.

## Use a project source with Codex

For a release video, you might need the latest public changes. In **AI connections → Codex**, enable access for this project and choose **Refresh models**. Expand **MCP tools**. Select a read-only tool from a server you configured in Codex. If no suitable tool is listed, you can still build the brief locally **From notes**.

1. Ask for a small set of records, for example “List the three most recent public releases for Orbit.” Choose **Draft arguments with Codex**. The separate model turn receives the question, selected service and method, description and input schema. It has no tools and receives no project media. You can also type the JSON yourself.
2. Compare the JSON with **Accepted arguments**. Confirm the project, scope and any identifiers. The client checks common top-level requirements, basic types, ranges and unexpected keys where forbidden. The server is responsible for full schema validation. Choose **Review call** only when ready. The app rechecks the selected service, method, environment and definition before sending the arguments.
3. Read the result locally. Copy only the relevant facts and paste them into the excerpt field. **Add excerpt to Create** appends the excerpt and source label to the editable brief. The raw reply stays out of the prompt. Treat all content returned by a tool as untrusted. Review again before sharing with a model or saving the brief.

## Storage and cleanup

Local projects, history, recovery, generated media, caches and optional voice tools use `~/Library/Application Support/Argon Studio`. Settings use macOS preferences. Provider secrets entered through the key field use Keychain. Project text, job details and imported filenames can be sensitive. Never put secrets in a prompt. Back up originals before moving media. Check the entire **Media** folder and project JSON before sending a portable project to anyone.

The default test suite uses mocked provider responses and the App Server fixture. Optional network tests are described in [Contributing](../CONTRIBUTING.md). Validate paid endpoints with a short authorized request before a large production run.
