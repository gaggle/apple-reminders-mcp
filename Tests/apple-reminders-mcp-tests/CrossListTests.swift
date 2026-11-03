import Foundation
import Testing

let otherTestList = ProcessInfo.processInfo.environment["REMINDERS_MCP_TEST_OTHER_LIST"] ?? "Sync Test 2"

extension EndToEnd {
    @Suite struct CrossListTests {
        let server: Server
        init() throws { server = try Server() }

        private func requireOtherList() throws {
            let lists = try server.call("list_lists", [:]) as! [[String: Any]]
            try #require(lists.contains { $0["name"] as? String == otherTestList },
                         "create a Reminders list named \"\(otherTestList)\" (or name another in REMINDERS_MCP_TEST_OTHER_LIST)")
        }

        /// Server.withReminder, also deleting it from the other list if it
        /// ended up there.
        private func withReminder(_ extra: [String: Any] = [:], _ body: (String) throws -> Void) throws {
            try server.withReminder(extra) { reminder in
                let id = reminder["id"] as! String
                defer { _ = try? server.call("delete_reminder", ["list": otherTestList, "id": id]) }
                try body(id)
            }
        }

        @Test func movesToAnotherList() throws {
            try requireOtherList()
            try withReminder(["due": "2030-01-02T09:30"]) { id in
                _ = try server.setFlagged(id, true)
                let moved = try server.call("update_reminder", ["list": testList, "id": id, "to_list": otherTestList]) as! [String: Any]
                #expect(moved["id"] as? String == id)
                #expect(moved["flagged"] as? Bool == true)
                #expect(moved["due"] as? String == "2030-01-02T09:30:00")
                #expect(try server.reminders(in: otherTestList)[id] != nil)
                #expect(try server.reminders()[id] == nil)
                let stale = try server.failure("update_reminder", ["list": testList, "id": id, "name": "x"])
                #expect(stale.contains("No reminder with id \(id)"))
            }
        }

        @Test func keepsTheLocation() throws {
            try requireOtherList()
            try withReminder(["location": somewhere]) { id in
                let moved = try server.call("update_reminder", ["list": testList, "id": id, "to_list": otherTestList]) as! [String: Any]
                #expect((moved["location"] as? [String: Any])?["title"] as? String == "Somewhere")
                let listed = try #require(try server.reminders(in: otherTestList)[id]?["location"] as? [String: Any])
                #expect(listed["title"] as? String == "Somewhere")
                #expect(listed["latitude"] as? Double == 51.5)
                #expect(listed["longitude"] as? Double == -0.12)
                #expect(listed["radius"] as? Double == 150)
                #expect(listed["trigger"] as? String == "arriving")
                let found = try server.call("find_reminders", ["has_location": true]) as! [[String: Any]]
                #expect(found.first { $0["id"] as? String == id }?["list"] as? String == otherTestList)
            }
        }

        @Test func changesOtherFieldsInTheSameCall() throws {
            try requireOtherList()
            try withReminder { id in
                let name = "renamed \(id)"
                let moved = try server.call("update_reminder", ["list": testList, "id": id, "to_list": otherTestList, "name": name]) as! [String: Any]
                #expect(moved["name"] as? String == name)
                #expect(try server.reminders(in: otherTestList)[id]?["name"] as? String == name)
            }
        }

        @Test func movingToItsOwnListKeepsItThere() throws {
            try withReminder { id in
                _ = try server.call("update_reminder", ["list": testList, "id": id, "to_list": testList])
                #expect(try server.reminders()[id] != nil)
            }
        }

        @Test func rejectsUnknownList() throws {
            try withReminder { id in
                let unknown = "no such list \(UUID().uuidString)"
                let message = try server.failure("update_reminder", ["list": testList, "id": id, "to_list": unknown, "name": "renamed"])
                #expect(message.contains("No list named \"\(unknown)\""))
                #expect(try server.reminders()[id]?["name"] as? String != "renamed")
            }
        }
    }
}
