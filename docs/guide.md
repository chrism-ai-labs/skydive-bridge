# Setup and recovery

[Back to the quick start](../README.md#quick-start)

## Remote setup

Run the Python server on Linux or macOS. Set `SKYDIVE_HOST` to a single existing OpenSSH alias for the Mac. Configure the user, port and key in your own SSH configuration. Check the host fingerprint independently before trusting it. Use an account with an active desktop session and keep the connection on a trusted network.

```sh
export SKYDIVE_HOST=my-mac
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes "$SKYDIVE_HOST" /usr/bin/swift --version
uv run --locked python client.py skydive_status
```

Leave the variable unset for a local Mac. A remote alias cannot contain a username, port or command. The bridge runs Swift through standard input on the Mac. It installs no remote service. Use a single controller for each Mac. Locks coordinate jobs in one local account only.

## Readiness

| Signal or error | What to check |
| --- | --- |
| Desktop unavailable | Wake the Mac and sign in normally. The bridge cannot unlock it. |
| Accessibility false | Check Privacy & Security on the Mac for the process executing the bridge. A terminal and an SSH session can have different permissions. Review the scope before granting access. |
| Typing false | Select typing mode in Skydive, then quit. The bridge does not use audio. |
| Panel already open | Finish any existing task and save your draft. A windowless background process can be reused only after checking its signature, windows and activity controls. |
| No verified editor | Check the app version and language. Leave the keyboard and mouse idle while the launcher acquires focus. |
| Cannot verify task store | The current reader requires one matching profile, the expected files and schema 4. Never edit the database to force a match. |
| No unambiguous file | Look for a tie by Date Added or a change to the Downloads folder. The bridge checks top-level regular files and skips aliases, links, hidden items and common partial download extensions. |

## Recover a result

Use the original instruction and the actual ten-character reference from the result or error. These examples assume actions have been enabled in this shell.

```sh
export SKYDIVE_ALLOW_ACTIONS=1
uv run --locked python client.py skydive_reply \
  '{"instruction":"Open Calculator. Stop there and tell me whether it opened.","reference":"0123456789"}'
uv run --locked python client.py collect_latest '{"reference":"0123456789"}'
```

The bridge reads Skydive’s local task database on the Mac in read-only mode. It matches a typed request, checks submission identity and requires a completed title carrying the reference. Missing or duplicate matches fail. [SQLite recovery](https://sqlite.org/wal.html#read_only_databases) handles a clean quit without creating sidecar files. A reply may be unavailable after an app update, history clean-up or interrupted submission.

If the client stopped before showing a reference, inspect the effect directly. Avoid sending the same instruction again just to fetch its reply.

## Transfer the latest download

```sh
SKYDIVE_ALLOW_ACTIONS=1 SKYDIVE_ALLOW_COPY=1 uv run --locked python client.py \
  finder_latest_download '{"copy_to_client":true}'
```

This reveals the file in Finder. A successful transfer returns a path on the **MCP server machine**, which can differ from the chat device. Private directories under `~/.local/state/skydive-bridge/` hold the copies until you remove them. No automatic upload to a chat. The transfer limit is 20 MiB. A file can still be unsafe even when its checksum matches.

## Stop and remove

Call `stop_skydive` for your own active task or use Stop in the Skydive panel. A cancellation request can race with an action. Check the actual app afterwards. A crash or a changed draft can prevent automatic shutdown.

Remove the server entry from your client configuration and restart the client. Revoke any permissions granted solely for this bridge. Local file copies, the checkout, your SSH configuration and Skydive history are separate.
