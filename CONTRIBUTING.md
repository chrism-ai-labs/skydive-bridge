# Testing Skydive Bridge

Run the Python checks on macOS or Linux. They use mocks, temporary files and a local socket pair.

```sh
uv sync --locked
uv run --locked python -m unittest -v
uv run --locked python client.py
SKYDIVE_ALLOW_ACTIONS=1 uv run --locked python client.py
```

Expect one tool in the first list and nine in the second. Neither command touches a desktop.

On the Mac, type-check the combined bridge and run the disposable SQLite fixture.

```sh
cat TaskReceipt.swift Session.swift Bridge.swift | swiftc -typecheck -
cat TaskReceipt.swift TestReceipt.swift | swift -
```

These tests need no Skydive session. For a live check use [the quick start](README.md#quick-start) on a test desktop you control. Report macOS and Skydive versions, language, local or SSH mode, the expected result and what happened. Remove usernames, filenames and task references from reports.
