# Status
**Updated:** 2026-12-29
**State:** active
**Summary:** Experimental macOS desktop bridge for local and remote MCP clients.
**Next:** Recheck launcher focus and task receipts when Skydive changes.

## Done recently

- Replaced the Downloads intro with a 30-second illustration of a remote Keynote export using the Mac interface. The README includes the matching prompt, an inline preview and a silent 1080p MP4. The export has not been tested on a live desktop.

- [Chrism AI](https://github.com/chrism-ai-labs/skydive-bridge) now hosts the project and setup prompts.

- Added a copyable setup prompt. Verified tool discovery, Mac readiness and registration in an isolated Codex configuration.

- Published the GNU GPLv3 licence and Chrism AI artwork.

- Initial standalone release. Status is enabled by default. Desktop actions and file transfers require explicit settings.

## In progress and open questions

Compatibility outside the tested English UI and task schema is unverified.

## Plan

Keep the readiness check independent of metered sessions. Exercise failure paths with synthetic records.

## Where it runs

The Python controller runs on macOS or Linux. Swift runs on the Mac. Chrism AI maintains this project.
