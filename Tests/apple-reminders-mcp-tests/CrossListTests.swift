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

        private func listed(in list: String) throws -> [String: [String: Any]] {
            let all = try server.call("list_reminders", ["list": list]) as! [[String: Any]]
            return Dictionary(uniqueKeysWithValues: all.map { ($0["id"] as! String, $0) })
        }

        /// Creates a reminder in the test list, runs body with it, and
        /// deletes it from whichever list it ended up in.
        private func withReminder(_ extra: [String: Any] = [:], _ body: (String) throws -> Void) throws {
            let created = try server.call("create_reminder", ["list": testList, "name": "test \(UUID().uuidString)"].merging(extra) { $1 })
            let id = (created as! [String: Any])["id"] as! String
            defer { for list in [testList, otherTestList] { _ = try? server.call("delete_reminder", ["list": list, "id": id]) } }
            try body(id)
        }

        @Test func movesToAnotherList() throws {
            try requireOtherList()
            try withReminder(["flagged": true, "due": "2030-01-02T09:30"]) { id in
                let moved = try server.call("update_reminder", ["list": testList, "id": id, "to_list": otherTestList]) as! [String: Any]
                #expect(moved["id"] as? String == id)
                #expect(moved["flagged"] as? Bool == true)
                #expect(moved["due"] as? String == "2030-01-02T09:30:00")
                #expect(try listed(in: otherTestList)[id] != nil)
                #expect(try listed(in: testList)[id] == nil)
                let stale = try server.failure("update_reminder", ["list": testList, "id": id, "name": "x"])
                #expect(stale.contains("No reminder with id \(id)"))
            }
        }

        @Test func changesOtherFieldsInTheSameCall() throws {
            try requireOtherList()
            try withReminder { id in
                let name = "renamed \(id)"
                let moved = try server.call("update_reminder", ["list": testList, "id": id, "to_list": otherTestList, "name": name]) as! [String: Any]
                #expect(moved["name"] as? String == name)
                #expect(try listed(in: otherTestList)[id]?["name"] as? String == name)
            }
        }

        @Test func movingToItsOwnListKeepsItThere() throws {
            try withReminder { id in
                _ = try server.call("update_reminder", ["list": testList, "id": id, "to_list": testList])
                #expect(try listed(in: testList)[id] != nil)
            }
        }

        @Test func rejectsUnknownList() throws {
            try withReminder { id in
                let unknown = "no such list \(UUID().uuidString)"
                let message = try server.failure("update_reminder", ["list": testList, "id": id, "to_list": unknown, "name": "renamed"])
                #expect(message.contains("No list named \"\(unknown)\""))
                #expect(try listed(in: testList)[id]?["name"] as? String != "renamed")
            }
        }
    }
}
