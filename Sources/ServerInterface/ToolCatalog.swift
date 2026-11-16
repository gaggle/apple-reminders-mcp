import MCP
import RemindersCore

private func prop(_ type: String, _ description: String) -> Value {
    .object(["type": .string(type), "description": .string(description)])
}

private func schema(_ properties: [String: Value], required: [String]) -> Value {
    .object([
        "type": "object",
        "properties": .object(properties),
        "required": .array(required.map { .string($0) }),
        "additionalProperties": false,
    ])
}

private let listProp = prop("string", "The list's name, exactly as list_lists shows it.")
private let idProp = prop("string", "The reminder's id, from list_reminders or create_reminder.")
private let locationProp: Value = .object([
    "type": .array(["object", "null"]),
    "description": "A place that triggers the reminder on arriving or leaving; null removes it.",
    "properties": .object([
        "title": prop("string", "The place's name, as Reminders shows it, e.g. \"Home\"."),
        "latitude": prop("number", "Latitude in degrees."),
        "longitude": prop("number", "Longitude in degrees."),
        "radius": prop("number", "Radius in meters. Defaults to Reminders' own."),
        "trigger": .object(["type": "string", "enum": .array(locationTriggers.map { .string($0) }),
                            "description": "When it fires. Defaults to arriving."]),
    ]),
    "required": .array(["title", "latitude", "longitude"]),
    "additionalProperties": false,
])
public let dueDescription = #""YYYY-MM-DD" for an all-day due date, "YYYY-MM-DDTHH:MM" for a specific local time."#

// Annotations tell the client which tools only read and which destroy, so
// it can approve the harmless ones freely and ask about the rest.
public let tools: [Tool] = [
    Tool(
        name: "list_lists",
        description: "Lists the user's Reminders lists, with each list's sections and how it's sorted; the Reminders app shows the order move_reminder sets only for lists sorted \"manual\".",
        inputSchema: schema([:], required: []),
        annotations: .init(title: "List Reminders lists", readOnlyHint: true)
    ),
    Tool(
        name: "list_reminders",
        description: "Lists the reminders in one list, in the list's manual order. Open ones only, unless include_completed is true.",
        inputSchema: schema([
            "list": listProp,
            "include_completed": prop("boolean", "Also return completed reminders. Defaults to false."),
        ], required: ["list"]),
        annotations: .init(title: "List reminders", readOnlyHint: true)
    ),
    Tool(
        name: "find_reminders",
        description: "Finds reminders across every list: flagged ones, ones with a location trigger, or with both filters given, ones that are both. Each comes with its list, for the tools that take one. Open ones only, unless include_completed is true.",
        inputSchema: schema([
            "flagged": prop("boolean", "Only flagged reminders."),
            "has_location": prop("boolean", "Only reminders that trigger on arriving at or leaving a place."),
            "include_completed": prop("boolean", "Also return completed reminders. Defaults to false."),
        ], required: []),
        annotations: .init(title: "Find reminders", readOnlyHint: true)
    ),
    Tool(
        name: "create_reminder",
        description: "Creates a reminder in an existing list and returns it, with its id. It starts unflagged and in no section; set_section and set_flagged change those.",
        inputSchema: schema([
            "list": listProp,
            "name": prop("string", "The reminder's title."),
            "notes": prop("string", "Notes shown under the title."),
            "due": prop("string", dueDescription),
            "location": locationProp,
        ], required: ["list", "name"]),
        annotations: .init(title: "Create reminder", readOnlyHint: false, destructiveHint: false, idempotentHint: false)
    ),
    Tool(
        name: "update_reminder",
        description: "Changes a reminder. Only the fields given are changed. Its section, flag and list are changed with set_section, set_flagged and move_reminder.",
        inputSchema: schema([
            "list": listProp,
            "id": idProp,
            "name": prop("string", "New title."),
            "notes": prop("string", "New notes; an empty string clears them."),
            "due": prop("string", dueDescription + " An empty string clears the due date."),
            "completed": prop("boolean", "Mark completed (true) or open again (false)."),
            "location": locationProp,
        ], required: ["list", "id"]),
        annotations: .init(title: "Update reminder", readOnlyHint: false, destructiveHint: false, idempotentHint: true)
    ),
    Tool(
        name: "move_reminder",
        description: "Moves a reminder, and returns it. Give exactly one of before, after and to_list. Before or after moves it next to another reminder in the same list. Only the order changes: in a list with sections, the Reminders app shows the order within each section, so to move a reminder into another section, call set_section. to_list moves it to another list, keeping its flag, notes, due date, priority, alerts, location trigger, repeat and tags, but not its section. When either list is shared, it's copied there and the original deleted, so its id changes; the reminder returned has the new one.",
        inputSchema: schema([
            "list": listProp,
            "id": idProp,
            "before": prop("string", "Id of the reminder to move it directly before."),
            "after": prop("string", "Id of the reminder to move it directly after."),
            "to_list": prop("string", "Another existing list to move it to. Reminders with subtasks, and subtasks, can't be moved to another list, nor can reminders with images or files attached be moved into or out of a shared one."),
        ], required: ["list", "id"]),
        annotations: .init(title: "Move reminder", readOnlyHint: false, destructiveHint: false, idempotentHint: true)
    ),
    Tool(
        name: "set_section",
        description: "Puts a reminder in a section of its list, and returns it.",
        inputSchema: schema([
            "list": listProp,
            "id": idProp,
            "section": prop("string", "The section's name; created at the end of the list if it doesn't exist. An empty string takes the reminder out of any section."),
        ], required: ["list", "id", "section"]),
        annotations: .init(title: "Set reminder section", readOnlyHint: false, destructiveHint: false, idempotentHint: true)
    ),
    Tool(
        name: "set_flagged",
        description: "Flags or unflags a reminder, and returns it.",
        inputSchema: schema([
            "list": listProp,
            "id": idProp,
            "flagged": prop("boolean", "Flag (true) or unflag (false)."),
        ], required: ["list", "id", "flagged"]),
        annotations: .init(title: "Flag reminder", readOnlyHint: false, destructiveHint: false, idempotentHint: true)
    ),
    Tool(
        name: "delete_reminder",
        description: "Deletes a reminder permanently. Reminders has no trash, so this can't be undone; completing it is usually what's wanted.",
        inputSchema: schema(["list": listProp, "id": idProp], required: ["list", "id"]),
        annotations: .init(title: "Delete reminder", readOnlyHint: false, destructiveHint: true, idempotentHint: true)
    ),
]
