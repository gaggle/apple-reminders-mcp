import Foundation
import MCP
import ServerInterface
import Testing

@Suite struct ToolCatalogTests {
    let all = tools(reminderKit: true)
    let publicOnly = tools(reminderKit: false)

    @Test func offersEveryTool() {
        #expect(all.map(\.name) == [
            "list_lists", "list_reminders", "find_reminders", "create_reminder", "update_reminder",
            "move_reminder", "set_section", "set_flagged", "delete_reminder",
        ])
    }

    @Test func onlyDeletingIsDestructive() {
        #expect(all.filter { $0.annotations.destructiveHint == true }.map(\.name) == ["delete_reminder"])
    }

    @Test func everyToolSaysWhetherItOnlyReads() {
        for tool in all { #expect(tool.annotations.readOnlyHint != nil, "\(tool.name)") }
    }

    @Test func withoutReminderKitOffersOnlyWhatEventKitCanDo() {
        #expect(publicOnly.map(\.name) == [
            "list_lists", "list_reminders", "find_reminders", "create_reminder", "update_reminder", "delete_reminder",
        ])
    }

    /// A model told about sections, flags or moving would go looking for
    /// tools that aren't there.
    @Test func withoutReminderKitNothingMentionsWhatNeedsIt() throws {
        let said = try publicOnly.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } + [instructions(reminderKit: false)]
        for text in said {
            for word in ["section", "flag", "move_reminder", "manual", "sort"] {
                #expect(!text.lowercased().contains(word), "\"\(word)\" in: \(text)")
            }
        }
    }

    @Test func withReminderKitTheInstructionsMentionSectionsAndFlags() {
        let text = instructions(reminderKit: true)
        #expect(text.contains("sections"))
        #expect(text.contains("flagged"))
    }

    @Test func pointsAMisplacedArgumentAtItsTool() {
        #expect(misplacedArgumentHint("section", reminderKit: true) == " (set_section sets it)")
        #expect(misplacedArgumentHint("name", reminderKit: true) == "")
        #expect(misplacedArgumentHint("section", reminderKit: false) == "")
    }

    @Test func findRemindersTakesASpanOfCompletions() throws {
        for catalog in [all, publicOnly] {
            let find = try #require(catalog.first { $0.name == "find_reminders" })
            let text = String(decoding: try JSONEncoder().encode(find), as: UTF8.self)
            #expect(text.contains("completed_since"))
        }
    }
}
