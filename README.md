![Skydive Bridge — Give your Mac a task. Get a reply.](docs/cover.png)

# Skydive Bridge

A [Chrism AI](https://github.com/chrism-ai-labs) project · [GNU GPLv3](LICENSE)

**Give an AI agent access to Mac apps through their menus and buttons.** Skydive Bridge connects an MCP client to ChatGPT Skydive on an awake, unlocked Mac. No app-specific connector required.

Five minutes before a talk, the venue asks for a PDF. The only copy of the slides is in Keynote on a Mac at home. One message to a connected agent can start the export, leave out presenter notes and save a copy to iCloud Drive.

<details>
<summary><strong>Watch the 30-second demo</strong> · From a Keynote file at home to a PDF on a phone</summary>

![Illustrated walkthrough. Skydive uses Keynote’s File menu to export Forum.key as a PDF without presenter notes. The PDF appears in Files on the phone after iCloud sync.](docs/skydive-bridge.webp)

[Download the intro in 1080p](https://github.com/chrism-ai-labs/skydive-bridge/raw/refs/heads/main/docs/skydive-bridge.mp4) · [Try the example](#try-a-real-task)

The animation illustrates the workflow with sample slides. It uses no Keynote-specific MCP server or API.

</details>

[Quick start](#quick-start) · [Connect a client](#connect-a-client) · [All nine tools](#tools) · [Safety](SECURITY.md) · [Troubleshooting](docs/guide.md)

> Independent community project. The integration relies on the English macOS interface and Skydive’s local task format. An app update can break it.

## Set up with an agent

Paste this into Claude Code, Codex, Antigravity, OpenCode or another coding agent with terminal access. Use your Mac directly, or connect over SSH from Linux or another Mac.

```text
Set up https://github.com/chrism-ai-labs/skydive-bridge for this
MCP client. Read the README and SECURITY.md. Use a fresh checkout.
Leave Skydive itself untouched. Skip interactive setup.
In the shell and client, set SKYDIVE_ALLOW_ACTIONS=0 and
SKYDIVE_ALLOW_COPY=0. Unset SKYDIVE_HOST for a local Mac. For a
remote Mac, ask for an existing SSH alias and use it as SKYDIVE_HOST.
Run the quick start commands up to and including skydive_status.
If status works, add the stdio server using absolute paths and this
client’s native settings. Preserve existing entries and approvals.
Check that the bridge offers only skydive_status. Tell me what passed,
what needs permission or a restart and how to undo the change.
```

A successful setup exposes just **`skydive_status`**. The check does not launch Skydive or use a Skydive session. [Enable desktop tasks](#run-one-supervised-task) separately when you can watch the Mac.

## Try a real task

After [setup and a supervised test](#run-one-supervised-task), put a small, non-sensitive sample deck called `Forum.key` on the Mac desktop. Check that [iCloud Drive](https://support.apple.com/en-us/118443) is active on both devices. Ask the connected agent to use `ask_skydive` with this instruction.

> Open Forum.key from the desktop in Keynote. Use File → Export To → PDF. Leave presenter notes and skipped slides out. Save Forum.pdf in iCloud Drive. Stop if a file would be replaced or a prompt needs approval. Leave the original unchanged. Report the result.

The bridge checks the input window, submits once, waits for a matching reply and asks Skydive to quit. The reply describes what Skydive saw. **Check the PDF in Files before sharing it.** The bridge cannot verify the contents of a general export.

The same pattern works for short tasks in desktop software without an API. Name the file, the menu action, the destination and when to stop. See [Keynote’s export options](https://support.apple.com/guide/keynote/export-to-powerpoint-or-another-file-format-tana0d19882a/mac).

### How download verification works

Use `latest_download`. The bridge checks three things before it reports success.

1. **The reply** belongs to the exact prompt sent in this call.
2. **Finder** has one file selected and its URL matches that reply.
3. **Downloads** still lists that file first by Date Added.

Need the file on the computer running the MCP server? Enable transfers separately. The bridge checks the file for changes and verifies the SHA-256 digest after transfer. If you only need the file, `finder_latest_download` skips Skydive entirely.

## Quick start

You need [uv](https://docs.astral.sh/uv/getting-started/installation/), Python 3.11 or newer and an awake, unlocked Mac with the Swift command line tools. Set up [Skydive in ChatGPT](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows), select typing mode and quit Skydive. Use an account and Mac you control.

```sh
git clone https://github.com/chrism-ai-labs/skydive-bridge.git
cd skydive-bridge
uv sync --locked
uv run --locked python client.py
```

You should see only `['skydive_status']`. On the Mac, run the check below. From another Mac or a Linux machine, first set `export SKYDIVE_HOST=my-mac` using your own [configured SSH alias](docs/guide.md#remote-setup).

```sh
uv run --locked python client.py skydive_status
```

![A live status response typeset for this guide. The Mac is unlocked, typing and Accessibility are available, and Skydive is closed.](docs/preflight.png)

Status never launches Skydive. Check that `desktop_available`, `typing` and `accessibility` are true. If any are false, see [setup and recovery](docs/guide.md).

### Run one supervised task

Read [what desktop access allows](SECURITY.md) first. Watch the Mac during your first test. This call uses Skydive plan usage.

```sh
SKYDIVE_ALLOW_ACTIONS=1 uv run --locked python client.py ask_skydive \
  '{"instruction":"Open Calculator. Stop there and tell me whether it opened."}'
```

Check Calculator yourself. A general reply is a report from Skydive. Only the specialised Downloads tools check the actual selection. Keep the returned `reference` for [recovery](docs/guide.md#recover-a-result).

## Connect a client

For [Codex](https://developers.openai.com/codex/mcp/), add the following to your user configuration after replacing both example paths. Run `pwd` in the checkout to find the directory. Other stdio MCP clients can use the same command, arguments and environment.

```toml
[mcp_servers.skydive]
command = "/absolute/path/skydive-bridge/.venv/bin/python"
args = ["/absolute/path/skydive-bridge/server.py"]
tool_timeout_sec = 120

[mcp_servers.skydive.env]
# SKYDIVE_HOST = "my-mac"      # Omit for a local Mac
# SKYDIVE_ALLOW_ACTIONS = "1"  # Enable desktop access after testing status
# SKYDIVE_ALLOW_COPY = "1"     # Also allow the built-in download transfer
```

Restart the client after changing these settings. Keep tool approvals enabled. The server uses standard input and output. It opens no network listener and needs no model API key.

## Tools

| Tool | What it does |
| --- | --- |
| `skydive_status` | Check readiness without launching Skydive. The only tool enabled by default. |
| `ask_skydive` | Send one text instruction and wait for a short answer. |
| `skydive_reply` | Recover a result from the original instruction and reference. |
| `latest_download` | Have Skydive select a file and independently verify it. |
| `collect_latest` | Recover and recheck a previous selection by reference. |
| `finder_latest_download` | Select the latest file using Finder directly. |
| `mac_controls` | Inspect labelled native buttons in a running app. |
| `mac_press` | Press a unique button using a fresh window snapshot. |
| `stop_skydive` | Request cancellation. With no bridge job, press the open panel’s Stop control if available. |

Only `ask_skydive` and `latest_download` launch Skydive. The Mac budgets 38 and 48 seconds respectively, plus cleanup. If a connection drops, **check the result before retrying**. A submitted task may have already acted.

## Compatibility and credits

Developed against macOS 27.2, Skydive 26.1222.1002638, English controls and task schema 4. A single local task profile is required for replies. See [how to test and contribute](CONTRIBUTING.md).

Thanks to [gulbaki/skydive-mcp](https://github.com/gulbaki/skydive-mcp) for the targeted Return approach, [Skydive Prompt Pad](https://github.com/hyderomar92-ai/skydive-prompt-pad) for investigating launcher focus, and [skydive-mac-cli](https://github.com/PallavAg/skydive-mac-cli/blob/main/docs/title-replies.md) for the task title technique. This project is independent of OpenAI.

## Licence

Copyright © 2026 Chrism AI. Skydive Bridge is free software under the [GNU General Public License, version 3 only](LICENSE). It comes without warranty. Third-party dependencies retain their own licences.
