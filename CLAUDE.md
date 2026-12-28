# Skydive Bridge

An independent MCP server for short desktop tasks on an unlocked Mac.
Start by reading STATUS.md (where things stand) and DECISIONS.md (why things are the way they are).

## Check

Run `uv run --locked python -m unittest -v` and the Swift checks in CONTRIBUTING.md.
Use a disposable fixture for task records. Never copy a live database into a test.

## Run it

Run `uv sync --locked` and `uv run --locked python client.py` for the default tool list.
See README.md for local and remote setup. Keep the two opt-in flags off during setup.

## Release

Test a clean checkout and inspect the full public diff, including images and author metadata.
Keep host aliases, configuration, captured downloads and real task text outside Git.
Verify the public README after an authorised release. Restore a known-good version with a revert.
