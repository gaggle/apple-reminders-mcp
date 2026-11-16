import MCP
import ServerInterface
import Testing

@Suite struct ToolCatalogTests {
    @Test func offersEveryTool() {
        #expect(tools.map(\.name) == [
            "list_lists", "list_reminders", "find_reminders", "create_reminder", "update_reminder",
            "move_reminder", "set_section", "set_flagged", "delete_reminder",
        ])
    }

    @Test func onlyDeletingIsDestructive() {
        #expect(tools.filter { $0.annotations.destructiveHint == true }.map(\.name) == ["delete_reminder"])
    }

    @Test func everyToolSaysWhetherItOnlyReads() {
        for tool in tools { #expect(tool.annotations.readOnlyHint != nil, "\(tool.name)") }
    }
}
