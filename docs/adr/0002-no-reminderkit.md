# ReminderKit is on by default, and one flag turns it off

The server uses ReminderKit, Apple's private framework, for what EventKit doesn't expose: sections, flags, manual order and moves between lists. Started with `--no-reminderkit` it uses EventKit alone. The tools that need ReminderKit are then not offered and not callable, and nothing the server says or returns mentions what they did.

## Why

ReminderKit is undocumented and can change with any macOS update, and it writes to the user's real reminders. Checking every class and selector before use makes a change fail loudly, but it doesn't make the framework supported. Someone who wants only Apple's supported API touching their data, or whose macOS has just broken ReminderKit, needs a way to keep the rest of the server working.

It is on by default because sections, flags and order are most of the reason to use this server over the others; a server that ships without them unless asked would hide what it is for.

The flag is named for the framework, not `--only-public`, because that would promise more than it does. Getting the Reminders permission prompt at all relies on an undocumented system call (see `Disclaim.swift`), with no public alternative, so the server is never purely on public API. `--no-reminderkit` says exactly what is turned off.

Tools are left out, not offered and then refused. A model that sees `set_section` will call it, and one that reads "sections" in a description will go looking for the tool; an error on every such call costs a turn and teaches nothing the tool list couldn't have said.

## Consequences

- Without ReminderKit, reminders come oldest first: EventKit returns them in no order, and creation order at least stays put between calls.
- A reminder's flag and section are left out of the output, not reported as false or empty, since they aren't known.
- `find_reminders` loses its `flagged` filter and finds by location only.
- Every description that mentions a ReminderKit feature has a second wording. A unit test checks that nothing offered without ReminderKit mentions sections, flags, moving or sorting, so a new description can't leak one.
- `RemindersCore` exits if ReminderKit is reached while turned off. That is a bug in the caller, not a state to recover from.
- `reminders-bridge` has no such flag. It is a debugging tool, and its commands each use one framework or the other already.
