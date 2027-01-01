# Security and private data

Report a suspected security issue privately through [GitHub private vulnerability reporting](https://github.com/ArgonStark/Argon-Studio/security/advisories/new) if available. If this option is unavailable, open an issue requesting a private contact channel without technical details. Never post credentials, tokens, project files or real user data. Share the affected version, expected behavior, impact and minimal synthetic reproduction privately.

## Trust boundaries

- Treat project files, source footage, prompts, imported catalogs, models and workflows as untrusted until inspected. Open shared projects from people you trust. A Mac project can refer to files outside its own folder. A portable folder can contain every imported asset, including unused sources.
- Store API credentials only in the connection fields. Keep service keys out of prompts, screenshots and exports. If exposed, revoke them at the provider. Removing a saved Keychain item only changes local access.
- The app requests review before external generation. Inspect project directions, filenames, quoted material, source notes and selected media before submission. A prompt from a fork may contain unwanted instructions.
- Model output and media metadata can be inaccurate. Review generated plans, the actual media, credits and voice permissions. Public availability does not establish a right to redistribute.
- Only run trusted tools, Python scripts, npm projects, MCP servers, local model nodes and Blender or Remotion projects. They run with their own permissions. Studio is not a security boundary for these processes.
- Review the version and source of dependencies. The local macOS build uses an ad-hoc signature. It is intended for development and personal testing.

Use separate, non-sensitive test projects for reproductions. The current development line is 0.2.x on the main branch.
