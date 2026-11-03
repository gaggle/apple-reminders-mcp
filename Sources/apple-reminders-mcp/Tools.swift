import EventKit
import Foundation
import MCP
import RemindersCore

struct ToolError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct Args {
    private let raw: [String: Value]
    init(_ raw: [String: Value]) { self.raw = raw }

    func string(_ key: String) -> String? { raw[key]?.stringValue }
    func bool(_ key: String) -> Bool? { raw[key]?.boolValue }
    func value(_ key: String) -> Value? { raw[key] }
    func require(_ key: String) throws -> String {
        guard let value = string(key) else { throw ToolError("missing argument: \(key)") }
        return value
    }
}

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
private let dueDescription = #""YYYY-MM-DD" for an all-day due date, "YYYY-MM-DDTHH:MM" for a specific local time."#

// Annotations tell the client which tools only read and which destroy, so
// it can approve the harmless ones freely and ask about the rest.
let tools: [Tool] = [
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

private struct ListOut: Encodable {
    let id: String
    let name: String
    let sections: [String]
    let sorting: String?
}

private struct ReminderOut: Encodable {
    let id: String
    let name: String
    let notes: String
    let completed: Bool
    let flagged: Bool
    let due: String?
    let allDay: Bool
    let recurrence: String?
    let section: String?
    let location: LocationJSON?
    let list: String?

    init(_ r: ReminderJSON, list: String? = nil) {
        id = r.id
        name = r.name
        notes = r.body
        completed = r.completed
        flagged = r.flagged
        // Midnight is noise on an all-day date.
        due = r.allDay ? r.due.map { String($0.prefix(10)) } : r.due
        allDay = r.allDay
        recurrence = r.recurrence
        section = r.section
        location = r.location
        self.list = list
    }
}

private func json<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return String(data: try encoder.encode(value), encoding: .utf8)!
}

private func list(_ args: Args) throws -> EKCalendar {
    try list(named: try args.require("list"))
}

private func list(named name: String) throws -> EKCalendar {
    guard let cal = findCalendar(named: name, createIfMissing: false) else {
        let names = reminderLists().map(\.title).joined(separator: ", ")
        throw ToolError("No list named \"\(name)\". Lists: \(names)")
    }
    return cal
}

private func reminder(_ args: Args) throws -> EKReminder {
    let cal = try list(args)
    let id = try args.require("id")
    guard let item = findReminder(id: id, inList: cal.title) else {
        throw ToolError("No reminder with id \(id) in \"\(cal.title)\".")
    }
    return item
}

private func parseDue(_ s: String) throws -> DateComponents {
    let comps = s.contains("T")
        ? dueDateComponents(fromWire: s, allDay: false)
        : dueDateComponents(fromWire: s + "T00:00:00", allDay: true)
    guard let comps else { throw ToolError("Can't read due date \"\(s)\". \(dueDescription)") }
    return comps
}

private func parseLocation(_ value: Value) throws -> LocationJSON? {
    if value.isNull { return nil }
    guard let fields = value.objectValue else { throw ToolError("location must be an object, or null to remove it.") }
    func number(_ key: String) -> Double? { fields[key]?.doubleValue ?? fields[key]?.intValue.map(Double.init) }
    guard let title = fields["title"]?.stringValue, !title.isEmpty else { throw ToolError("location needs a title.") }
    // Without coordinates Reminders keeps the place but never fires.
    guard let latitude = number("latitude"), let longitude = number("longitude"),
          (-90...90).contains(latitude), (-180...180).contains(longitude)
    else { throw ToolError("location needs a latitude (-90 to 90) and longitude (-180 to 180).") }
    let radius = number("radius")
    if let radius, radius <= 0 { throw ToolError("location radius must be positive.") }
    let trigger = fields["trigger"]?.stringValue ?? "arriving"
    guard locationTriggers.contains(trigger) else {
        throw ToolError("location trigger must be one of: \(locationTriggers.joined(separator: ", ")).")
    }
    return LocationJSON(title: title, latitude: latitude, longitude: longitude, radius: radius, trigger: trigger)
}

private func out(_ item: EKReminder) -> ReminderOut {
    let sections = ListSections(calendar: item.calendar)
    let section = sections.all().isEmpty ? nil : sections.sectionName(ofReminder: item.calendarItemIdentifier)
    let flagged = ReminderFlags().flagged(among: [item.calendarItemIdentifier]).contains(item.calendarItemIdentifier)
    return ReminderOut(toJSON(item, section: section, flagged: flagged))
}

// Each tool that writes saves once, to EventKit or to ReminderKit, never
// both: a failure between two saves would leave half a change behind.
private func save(_ item: EKReminder) throws {
    do { try store.save(item, commit: true) } catch { throw ToolError("Saving failed: \(error)") }
}

func listLists() throws -> String {
    try json(reminderLists().map { cal in
        ListOut(id: cal.calendarIdentifier, name: cal.title, sections: ListSections(calendar: cal).all().map(\.name),
                sorting: ReminderOrdering(calendar: cal).sortingStyle())
    })
}

func listReminders(_ args: Args) throws -> String {
    let cal = try list(args)
    let includeCompleted = args.bool("include_completed") ?? false
    let reminders = ReminderOrdering(calendar: cal).sorted(fetchReminders(in: cal).filter { includeCompleted || !$0.isCompleted })
    let sections = ListSections(calendar: cal)
    let hasSections = !sections.all().isEmpty
    let flagged = ReminderFlags().flagged(among: reminders.map(\.calendarItemIdentifier))
    return try json(reminders.map {
        let id = $0.calendarItemIdentifier
        return ReminderOut(toJSON($0, section: hasSections ? sections.sectionName(ofReminder: id) : nil, flagged: flagged.contains(id)))
    })
}

func findReminders(_ args: Args) throws -> String {
    let (onlyFlagged, onlyLocated) = (args.bool("flagged") == true, args.bool("has_location") == true)
    guard onlyFlagged || onlyLocated else { throw ToolError("Give flagged or has_location, or both.") }
    let includeCompleted = args.bool("include_completed") ?? false
    let found = reminderLists().map { cal in
        (cal, fetchReminders(in: cal).filter {
            (includeCompleted || !$0.isCompleted) && (!onlyLocated || reminderLocation($0) != nil)
        })
    }
    // One flag fetch for every list.
    let flagged = ReminderFlags().flagged(among: found.flatMap { $0.1.map(\.calendarItemIdentifier) })
    var result: [ReminderOut] = []
    for (cal, reminders) in found {
        let matching = reminders.filter { !onlyFlagged || flagged.contains($0.calendarItemIdentifier) }
        guard !matching.isEmpty else { continue }
        let sections = ListSections(calendar: cal)
        let hasSections = !sections.all().isEmpty
        for item in ReminderOrdering(calendar: cal).sorted(matching) {
            let id = item.calendarItemIdentifier
            result.append(ReminderOut(toJSON(item, section: hasSections ? sections.sectionName(ofReminder: id) : nil,
                                             flagged: flagged.contains(id)), list: cal.title))
        }
    }
    return try json(result)
}

func createReminder(_ args: Args) throws -> String {
    let cal = try list(args)
    let item = EKReminder(eventStore: store)
    item.calendar = cal
    item.title = try args.require("name")
    item.notes = args.string("notes")
    if let due = args.string("due") { item.dueDateComponents = try parseDue(due) }
    if let location = args.value("location") { setLocation(item, try parseLocation(location)) }
    try save(item)
    return try json(out(item))
}

func updateReminder(_ args: Args) throws -> String {
    let item = try reminder(args)
    if let name = args.string("name") { item.title = name }
    if let notes = args.string("notes") { item.notes = notes }
    if let due = args.string("due") { item.dueDateComponents = due.isEmpty ? nil : try parseDue(due) }
    if let completed = args.bool("completed") { item.isCompleted = completed }
    if let location = args.value("location") { setLocation(item, try parseLocation(location)) }
    try save(item)
    return try json(out(item))
}

func moveReminder(_ args: Args) throws -> String {
    let item = try reminder(args)
    let (before, after, toList) = (args.string("before"), args.string("after"), args.string("to_list"))
    guard [before, after, toList].compactMap({ $0 }).count == 1 else {
        throw ToolError("Give exactly one of before, after and to_list. To place a reminder in another list, move it there, then within it.")
    }
    if let toList {
        let target = try list(named: toList)
        guard target.calendarIdentifier != item.calendar.calendarIdentifier else { return try json(out(item)) }
        let id = try moveToList(item.calendarItemIdentifier, from: item.calendar, to: target)
        // EventKit's cached copy is still in the old list.
        store.reset()
        guard let moved = findReminder(id: id, inList: target.title) else {
            throw ToolError("Moved, but reminder \(id) doesn't show in \"\(target.title)\" yet.")
        }
        return try json(out(moved))
    }
    let siblingID = (before ?? after)!
    guard let sibling = findReminder(id: siblingID, inList: item.calendar.title) else {
        throw ToolError("No reminder with id \(siblingID) in \"\(item.calendar.title)\".")
    }
    // Ids match case-insensitively, so compare the reminders found.
    let (id, siblingItemID) = (item.calendarItemIdentifier, sibling.calendarItemIdentifier)
    guard siblingItemID != id else { throw ToolError("Can't move a reminder next to itself.") }
    let ordering = ReminderOrdering(calendar: item.calendar)
    guard !ordering.isSubtask(id), !ordering.isSubtask(siblingItemID) else {
        throw ToolError("Subtasks can't be moved, or moved next to.")
    }
    ordering.move(id, after: after != nil, sibling: siblingItemID)
    return try json(out(item))
}

func setSection(_ args: Args) throws -> String {
    let item = try reminder(args)
    let section = try args.require("section")
    ListSections(calendar: item.calendar).move(reminder: item.calendarItemIdentifier, to: section.isEmpty ? nil : section)
    return try json(out(item))
}

func setFlagged(_ args: Args) throws -> String {
    let item = try reminder(args)
    guard let flagged = args.bool("flagged") else { throw ToolError("missing argument: flagged") }
    ReminderFlags().setFlagged(item.calendarItemIdentifier, flagged)
    return try json(out(item))
}

func deleteReminder(_ args: Args) throws -> String {
    let item = try reminder(args)
    let deleted = out(item)
    do { try store.remove(item, commit: true) } catch { throw ToolError("Deleting failed: \(error)") }
    return try json(["deleted": deleted])
}
