# apple-reminders-mcp

An MCP server that lets Claude, or any MCP client, read and manage your Apple Reminders on macOS: lists, list sections, manual order, due dates, notes, flags, location triggers and completion. It comes with `reminders-bridge`, a command-line tool over the same library.

Both are built on `RemindersCore`: EventKit for reminders and lists, and ReminderKit, the private framework the Reminders app itself uses, for list sections, manual order and flags, which EventKit doesn't expose, and for moving reminders between lists.

Requires macOS 14 or later and Swift 6.

## The MCP server

```bash
scripts/install.sh
claude mcp add --scope user reminders -- "$HOME/Library/Application Support/apple-reminders-mcp/Reminders MCP"
```

Tools: `list_lists`, `list_reminders`, `find_reminders`, `create_reminder`, `update_reminder`, `move_reminder`, `set_section`, `set_flagged`, `delete_reminder`. Only `delete_reminder` is marked destructive; Reminders has no trash, so it's the one worth leaving on "ask".

Every reminder is addressed within its list, so a reminder id from one list can't touch another. Due dates are local wall-clock time: `YYYY-MM-DD` for an all-day due date, `YYYY-MM-DDTHH:MM` for a specific time.

`find_reminders` searches every list for flagged reminders, reminders with a location trigger, or both, and says which list each is in.

A location trigger ("when I arrive home") has a place title, latitude, longitude, an optional radius in meters, and fires on `arriving` or `leaving`. `create_reminder` and `update_reminder` set one from coordinates; `null` removes it. Location triggers are plain EventKit; "getting in or out of the car" and "when messaging" triggers aren't visible to it, and aren't shown.

Reminders are listed in the list's manual order, the one the Reminders app shows when a list is sorted manually; `list_lists` says how each list is sorted. `move_reminder` puts a reminder directly before or after another in the same list. It only changes the order, and in a list with sections the Reminders app shows the order within each section, so `set_section` is what moves a reminder into another one. Subtasks can't be moved.

`move_reminder` with `to_list` moves a reminder to another existing list instead, through ReminderKit. Its flag, notes, due date, priority, alerts, location trigger, repeat, tags and links come along; its section doesn't. iCloud doesn't allow a move into or out of a shared list, so there, like the Reminders app, it copies the reminder and deletes the original in one save, and the reminder gets a new id, which `move_reminder` returns. Reminders with subtasks, and subtasks, can't be moved to another list, and nor can reminders with images or files attached be moved into or out of a shared one: ReminderKit won't let the copy read them.

### Reminders access

macOS grants Reminders access to a process's *responsible* app — for an MCP server, the client that launched it, which doesn't declare Reminders usage, so the request is denied without a prompt. The server relaunches itself with responsibility disclaimed, making itself the one asking. macOS names it by its file name, so it's installed as "Reminders MCP", with the reason coming from the Info.plist embedded in the binary. The first run asks for access.

`install.sh` signs with a valid Apple Development identity if there is one, so the permission survives reinstalls; otherwise ad-hoc, and each rebuild asks again. `APPLE_REMINDERS_MCP_SIGN_IDENTITY` overrides the choice (`-` for ad-hoc).

## reminders-bridge

```bash
swift build -c release --product reminders-bridge
reminders-bridge get-lists
reminders-bridge get-reminders --list Chores
```

Commands: `get-lists`, `get-reminders`, `create-reminder`, `set-body`, `set-name`, `complete`, `uncomplete`, `set-due`, `set-section`, `set-flagged`, `move` (`--before` or `--after` another id, or `--to-list` another existing list, printing the reminder's id there), `alert`, `delete`. JSON out; every id-based command is scoped to `--list`.

## Sections, order, flags and list moves use a private framework

Sections, manual order, flags and moves between lists go through ReminderKit, which Apple doesn't document and can change with any macOS update. Every class and selector is checked before use, so if it changes, anything touching them exits instead of half-working. Everything else uses EventKit.

Every tool call and bridge command saves once, to one of the two: a reminder's section and flag are set on their own, never alongside an EventKit change, so a failure can't leave half a change behind. See [the decision](docs/adr/0001-one-save-per-tool.md).

## Tests

```bash
scripts/test.sh
```

End-to-end, against real Reminders: a test process can't get Reminders access itself, so the tests drive the server, installed as "Reminders MCP Tests" (the first run asks for access). They work in an existing list, "Sync Test" unless `REMINDERS_MCP_TEST_LIST` names another, touching only reminders they create and delete, one suite at a time; the ordering and section tests also need it to have at least two sections. Moving between lists needs two more: an unshared one, "Sync Test 3" unless `REMINDERS_MCP_TEST_OTHER_LIST` names another, and one shared with someone, "Sync Test 2" unless `REMINDERS_MCP_TEST_SHARED_LIST` names another. Runs with Xcode's toolchain, for Swift Testing.

## License

Apache License 2.0; see [LICENSE](LICENSE) and [NOTICE](NOTICE).
