# apple-reminders-mcp

An MCP server to read and manage your Apple Reminders on macOS: lists, list sections, manual order, due dates, notes, flags, location triggers, completion, and moving reminders between lists.

It uses EventKit, Apple's public API, where it can. Much of Reminders is only reachable through ReminderKit, a private framework, which the server also uses unless started with `--no-reminderkit`.

Requires macOS 14 or later and Swift 6.

## Install

```bash
scripts/install.sh
claude mcp add --scope user apple-reminders -- "$HOME/Library/Application Support/Apple Reminders MCP/Reminders MCP"
```

The first run asks for access to Reminders.

Add `--no-reminderkit` to the end of the second line to stay off the private framework. Sections, manual order, flags and moves between lists are then unavailable, and their tools aren't offered. See [the decision](docs/adr/0002-no-reminderkit.md).

Set the `delete_reminder` tool's permission to "ask": Reminders has no trash.

## Reminders access

macOS would normally attribute the server's request for Reminders access to the MCP client that launched it, and deny it without a prompt. So the server is installed as a program of its own, "Reminders MCP", and relaunches itself so that it is the one asking. The relaunch uses an undocumented system call, with or without `--no-reminderkit`: there is no public way to get the prompt.

`install.sh` signs with a valid Apple Development identity if there is one, so the permission survives reinstalls; otherwise it signs ad-hoc, and each rebuild asks again. `APPLE_REMINDERS_MCP_SIGN_IDENTITY` overrides the choice (`-` for ad-hoc).

## Private framework

Reminders and lists go through EventKit, the public API. Sections, manual order, flags and moves between lists go through ReminderKit, the private framework the Reminders app itself uses. Apple doesn't document it and can change it with any macOS update, so every class and selector is checked before use: if one changes, the features that need it fail instead of half-working.

Every tool call saves once, to one of the two frameworks, so a failure can't leave half a change behind. See [the decision](docs/adr/0001-one-save-per-tool.md).

## reminders-bridge

A command-line tool built on the same library as the server, with JSON output. Useful for debugging.

```bash
swift build -c release --product reminders-bridge
reminders-bridge get-lists
reminders-bridge get-reminders --list Chores
```

## Tests

```bash
scripts/test.sh
```

This runs the unit tests and the end-to-end tests; `swift test` alone runs only the unit tests.

The end-to-end tests run against real Reminders. A test process can't get Reminders access itself, so they drive the server, installed as "Reminders MCP Tests"; the first run asks for access. They touch only reminders they create, and need Xcode's toolchain for Swift Testing.

They need three existing lists:

| List | Default name | Override | Needs |
|---|---|---|---|
| Main | Test Main | `REMINDERS_MCP_TEST_MAIN` | At least two sections |
| Other | Test Other | `REMINDERS_MCP_TEST_OTHER` | Not shared |
| Shared | Test Shared | `REMINDERS_MCP_TEST_SHARED` | Shared with someone |

## License

Apache License 2.0; see [LICENSE](LICENSE) and [NOTICE](NOTICE).
