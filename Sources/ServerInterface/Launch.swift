/// How the server was asked to start.
public enum Launch: Equatable {
    case run(reminderKit: Bool)
    case help
    /// An argument it doesn't know.
    case invalid(String)
}

public func parseLaunch(_ arguments: [String]) -> Launch {
    var reminderKit = true
    for argument in arguments {
        switch argument {
        case "--no-reminderkit": reminderKit = false
        case "--help", "-h": return .help
        default: return .invalid(argument)
        }
    }
    return .run(reminderKit: reminderKit)
}

public let helpText = """
    usage: "Reminders MCP" [--no-reminderkit]

    An MCP server for Apple Reminders, speaking MCP over stdin and stdout.
    An MCP client starts it; there is nothing to type at it.

      --no-reminderkit  Use only EventKit, Apple's public API. Sections, flags,
                        manual order and moves between lists need ReminderKit,
                        a private framework, so their tools aren't offered.
      -h, --help        Show this.
    """

public func instructions(reminderKit: Bool) -> String {
    let finding = reminderKit ? "find flagged or location-triggered reminders" : "find location-triggered reminders"
    return """
        Reads and manages the user's Apple Reminders. Every reminder lives in a list, \
        and every call that touches a reminder names its list; call list_lists to see \
        what exists, or find_reminders to \(finding) across every list. \
        \(reminderKit ? "Lists can be divided into sections. " : "")Due dates are local wall-clock \
        time: "YYYY-MM-DD" for an all-day due date, "YYYY-MM-DDTHH:MM" for a specific time.
        """
}

/// For an argument a tool doesn't take: the tool that does, if there is one.
public func misplacedArgumentHint(_ argument: String, reminderKit: Bool) -> String {
    guard reminderKit else { return "" }
    return ["section": " (set_section sets it)", "flagged": " (set_flagged sets it)",
            "to_list": " (move_reminder takes it)"][argument] ?? ""
}
