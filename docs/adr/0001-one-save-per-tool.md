# Each tool call is one save to one store

Reminders data sits behind two layers: EventKit, public and stable, and ReminderKit, private, which holds what EventKit doesn't expose (sections, flags, manual order). The two keep things apart that the Reminders app shows together: which list a reminder is in is a property on the reminder in EventKit, while its order and section are properties of the list in ReminderKit.

Every tool and every bridge command makes exactly one save, to one store. It may read from the other. Tools may shape arguments and output for an agent, but don't combine writes, so a "move it there" that changes list, order and section is several calls, not one.

## Why

A call that writes to both stores can fail halfway: saved in EventKit, not in ReminderKit, leaving a state nobody asked for and that the caller can't see. ReminderKit is private and may break with any macOS release; when it does, the break should show as a ReminderKit tool failing whole, not as partial writes inside tools that also touch EventKit. One save per call keeps every failure all-or-nothing and attributable to one layer.

## Consequences

- Section and flag have their own tools rather than being fields on create and update.
- Moving to another list is a ReminderKit save on move_reminder, not an EventKit edit: into or out of a shared list, iCloud only allows copying the reminder and deleting the original, which only ReminderKit can do in one save. Placing it in that list's order is a separate move.
- Reordering doesn't change section, though the Reminders app's drag does; an agent that wants both makes both calls.
