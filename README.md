![Skydive Bridge — Give your Mac a task. Get a reply.](docs/cover.png)

# Skydive Bridge

A [Chrism AI](https://github.com/SAI-sentinal-ai) project · [GNU GPLv3](LICENSE)

**Send a text task to ChatGPT Skydive on your Mac from an MCP client.** Run the bridge on the Mac itself or reach it over an existing SSH connection. The bridge checks which window has focus, submits once, waits for a matching reply and asks Skydive to quit.

[Quick start](#quick-start) · [Connect a client](#connect-a-client) · [All nine tools](#tools) · [Safety](SECURITY.md) · [Troubleshooting](docs/guide.md)

> Independent community project. The integration relies on the English macOS interface and Skydive’s local task format. An app update can break it.

## Try a real task

> Find the newest completed file in Downloads. Select it in Finder and tell me its name. Leave the file where it is.

Use `latest_download`. The bridge checks three things before it reports success.

1. **The reply** belongs to the exact prompt sent in this call.
2. **Finder** has one file selected and its URL matches that reply.
3. **Downloads** still lists that file first by Date Added.

Need the file on the computer running the MCP server? Enable transfers separately. The bridge checks the file for changes and verifies the SHA-256 digest after transfer. If you only need the file, `finder_latest_download` skips Skydive entirely.

## Quick start

You need [uv](https://docs.astral.sh/uv/getting-started/installation/), Python 3.11 or newer and an awake, unlocked Mac with the Swift command line tools. Set up [Skydive in ChatGPT](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows), select typing mode and quit Skydive. Use an account and Mac you control.

```sh
git clone https://github.com/SAI-sentinal-ai/skydive-bridge.git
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
