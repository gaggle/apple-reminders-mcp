import EventKit
import Foundation
import MCP
import RemindersCore
import ServerInterface

let reminderKit: Bool
switch parseLaunch(Array(CommandLine.arguments.dropFirst())) {
case .run(let withReminderKit): reminderKit = withReminderKit
case .help:
    print(helpText)
    exit(0)
case .invalid(let argument):
    eprint("unknown argument: \(argument)\n\n\(helpText)")
    exit(2)
}
reminderKitEnabled = reminderKit
let tools = ServerInterface.tools(reminderKit: reminderKit)

relaunchDisclaimedIfNeeded()

let version = "0.1.0"
let accessGranted = requestAccess()

let server = Server(
    name: "apple-reminders",
    version: version,
    title: "Apple Reminders",
    instructions: instructions(reminderKit: reminderKit),
    capabilities: .init(tools: .init(listChanged: false))
)

await server.withMethodHandler(ListTools.self) { _ in
    .init(tools: tools)
}

await server.withMethodHandler(CallTool.self) { params in
    do {
        guard accessGranted else {
            throw ToolError("""
                Reminders access isn't granted to Reminders MCP. \
                Allow it in System Settings > Privacy & Security > Reminders, then restart the server.
                """)
        }
        // EventKit caches what it's read, and writes some of it back: a
        // new reminder goes onto its cached copy of the list's order, so a
        // stale copy undoes any move made since. Each call starts fresh.
        store.reset()
        let args = Args(params.arguments ?? [:])
        // Clients ignore additionalProperties, so an argument a tool doesn't
        // take, such as section or flagged on create_reminder, would
        // otherwise be dropped without a word.
        if let properties = tools.first(where: { $0.name == params.name })?.inputSchema.objectValue?["properties"]?.objectValue {
            for key in (params.arguments ?? [:]).keys.sorted() where properties[key] == nil {
                throw ToolError("\(params.name) doesn't take \(key)\(misplacedArgumentHint(key, reminderKit: reminderKit))")
            }
        }
        // The tools left out without ReminderKit aren't callable either.
        guard tools.contains(where: { $0.name == params.name }) else { throw ToolError("unknown tool: \(params.name)") }
        let output: String
        switch params.name {
        case "list_lists": output = try listLists()
        case "list_reminders": output = try listReminders(args)
        case "find_reminders": output = try findReminders(args)
        case "create_reminder": output = try createReminder(args)
        case "update_reminder": output = try updateReminder(args)
        case "move_reminder": output = try moveReminder(args)
        case "set_section": output = try setSection(args)
        case "set_flagged": output = try setFlagged(args)
        case "delete_reminder": output = try deleteReminder(args)
        default: throw ToolError("unknown tool: \(params.name)")
        }
        return .init(content: [.text(text: output, annotations: nil, _meta: nil)], isError: false)
    } catch {
        return .init(content: [.text(text: "\(error)", annotations: nil, _meta: nil)], isError: true)
    }
}

try await server.start(transport: StdioTransport())
await server.waitUntilCompleted()
