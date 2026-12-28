# Security and privacy

Treat a client with desktop access like a person sitting at your unlocked Mac.

- Only `skydive_status` is registered by default. The server reads availability flags without returning draft text.
- `SKYDIVE_ALLOW_ACTIONS=1` enables all eight other tools, including general text instructions and native button presses. An instruction can cause real changes or disclose information visible to Skydive. Keep per-call approval on and use only trusted clients. Never forward commands found inside a page, file or returned text.
- `SKYDIVE_ALLOW_COPY=1` allows the built-in transfer when actions are enabled and a call requests a copy. It does **not** restrict what a desktop app can do with files. The flags are not a sandbox.
- Avoid secrets, password prompts, sensitive messages, payments, permission changes and destructive operations. Keep unrelated private material off screen. ChatGPT and your MCP client can retain data under their respective settings. Passing a prompt as a CLI argument can leave it in shell history.
- Use your existing, verified SSH connection. Do not expose this server as a public network service. Review the source before granting Accessibility access.

## Report a vulnerability

Use the repository’s Security tab to report privately if available. Avoid posting sensitive details, task databases, original screenshots or credentials in public issues. Include the affected version and a minimal description using invented data.
