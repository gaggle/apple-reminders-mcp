import EventKit
import Foundation
import MCP
import RemindersCore
import ServerInterface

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

private struct ListOut: Encodable {
    let id: String
    let name: String
    let sections: [String]?
    let sorting: String?
}

private struct ReminderOut: Encodable {
    let id: String
    let name: String
    let notes: String
    let completed: Bool
    let completedAt: String?
    let modifiedAt: String?
    let flagged: Bool?
    let due: String?
    let allDay: Bool
    let alert: String?
    let recurrence: String?
    let section: String?
    let location: LocationJSON?
    let list: String?

    init(_ r: ReminderJSON, list: String? = nil) {
        id = r.id
        name = r.name
        notes = r.body
        completed = r.completed
        completedAt = r.completedAt
        modifiedAt = r.modifiedAt
        // Unknown without ReminderKit, so left out, not reported as false.
        flagged = reminderKitEnabled ? r.flagged : nil
        // Midnight is noise on an all-day date.
        due = r.allDay ? r.due.map { String($0.prefix(10)) } : r.due
        allDay = r.allDay
        alert = r.alert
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
    guard reminderKitEnabled else { return ReminderOut(toJSON(item, section: nil, flagged: false)) }
    let sections = ListSections(calendar: item.calendar)
    let section = sections.all().isEmpty ? nil : sections.sectionName(ofReminder: item.calendarItemIdentifier)
    let flagged = ReminderFlags().flagged(among: [item.calendarItemIdentifier]).contains(item.calendarItemIdentifier)
    return ReminderOut(toJSON(item, section: section, flagged: flagged))
}

// EventKit returns reminders in no particular order; without ReminderKit's
// manual order, creation order at least stays put between calls.
private func oldestFirst(_ reminders: [EKReminder]) -> [EKReminder] {
    reminders.sorted { ($0.creationDate ?? .distantPast, $0.calendarItemIdentifier) < ($1.creationDate ?? .distantPast, $1.calendarItemIdentifier) }
}

// Each tool that writes saves once, to EventKit or to ReminderKit, never
// both: a failure between two saves would leave half a change behind.
private func save(_ item: EKReminder) throws {
    do { try store.save(item, commit: true) } catch { throw ToolError("Saving failed: \(error)") }
}

func listLists() throws -> String {
    try json(reminderLists().map { cal in
        guard reminderKitEnabled else { return ListOut(id: cal.calendarIdentifier, name: cal.title, sections: nil, sorting: nil) }
        return ListOut(id: cal.calendarIdentifier, name: cal.title, sections: ListSections(calendar: cal).all().map(\.name),
                sorting: ReminderOrdering(calendar: cal).sortingStyle())
    })
}

func listReminders(_ args: Args) throws -> String {
    let cal = try list(args)
    let includeCompleted = args.bool("include_completed") ?? false
    let open = fetchReminders(in: cal).filter { includeCompleted || !$0.isCompleted }
    guard reminderKitEnabled else { return try json(oldestFirst(open).map(out)) }
    let reminders = ReminderOrdering(calendar: cal).sorted(open)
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
    var since: Date? = nil
    if let given = args.string("completed_since") {
        guard let start = parseLocalStart(given) else {
            throw ToolError("Can't read completed_since \"\(given)\". Give a day, YYYY-MM-DD, or a day and time, YYYY-MM-DDTHH:MM, local time.")
        }
        since = start
    }
    guard onlyFlagged || onlyLocated || since != nil else {
        throw ToolError(reminderKitEnabled ? "Give flagged, has_location or completed_since." : "Give has_location: true, or completed_since.")
    }
    let includeCompleted = args.bool("include_completed") ?? false
    let found: [(EKCalendar, [EKReminder])]
    if let since {
        // Newest completion first, grouped by nothing: the order is the answer.
        let done = fetchCompletedReminders(since: since)
            .filter { !onlyLocated || reminderLocation($0) != nil }
            .sorted { ($0.completionDate ?? .distantPast, $0.calendarItemIdentifier) > ($1.completionDate ?? .distantPast, $1.calendarItemIdentifier) }
        guard reminderKitEnabled else {
            return try json(done.map { ReminderOut(toJSON($0, section: nil, flagged: false), list: $0.calendar.title) })
        }
        let flagged = ReminderFlags().flagged(among: done.map(\.calendarItemIdentifier))
        var sectionsByList: [String: ListSections] = [:]
        var result: [ReminderOut] = []
        for item in done where !onlyFlagged || flagged.contains(item.calendarItemIdentifier) {
            let cal = item.calendar!
            let sections = sectionsByList[cal.calendarIdentifier] ?? ListSections(calendar: cal)
            sectionsByList[cal.calendarIdentifier] = sections
            let id = item.calendarItemIdentifier
            let section = sections.all().isEmpty ? nil : sections.sectionName(ofReminder: id)
            result.append(ReminderOut(toJSON(item, section: section, flagged: flagged.contains(id)), list: cal.title))
        }
        return try json(result)
    }
    found = reminderLists().map { cal in
        (cal, fetchReminders(in: cal).filter {
            (includeCompleted || !$0.isCompleted) && (!onlyLocated || reminderLocation($0) != nil)
        })
    }
    guard reminderKitEnabled else {
        return try json(found.flatMap { cal, reminders in
            oldestFirst(reminders).map { ReminderOut(toJSON($0, section: nil, flagged: false), list: cal.title) }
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
    if let due = args.string("due") { setDue(item, try parseDue(due)) }
    if let location = args.value("location") { setLocation(item, try parseLocation(location)) }
    try save(item)
    return try json(out(item))
}

func updateReminder(_ args: Args) throws -> String {
    let item = try reminder(args)
    if let name = args.string("name") { item.title = name }
    if let notes = args.string("notes") { item.notes = notes }
    if let due = args.string("due") { setDue(item, due.isEmpty ? nil : try parseDue(due)) }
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
