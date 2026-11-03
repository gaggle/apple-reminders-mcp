import Foundation
import Testing

let otherTestList = ProcessInfo.processInfo.environment["REMINDERS_MCP_TEST_OTHER_LIST"] ?? "Sync Test 3"
let sharedTestList = ProcessInfo.processInfo.environment["REMINDERS_MCP_TEST_SHARED_LIST"] ?? "Sync Test 2"

extension EndToEnd {
    @Suite struct CrossListTests {
        let server: Server
        init() throws { server = try Server() }

        private func requireLists() throws {
            let lists = try server.call("list_lists", [:]) as! [[String: Any]]
            try #require(lists.contains { $0["name"] as? String == otherTestList },
                         "create a Reminders list named \"\(otherTestList)\" (or name another in REMINDERS_MCP_TEST_OTHER_LIST)")
            try #require(lists.contains { $0["name"] as? String == sharedTestList },
                         "create a Reminders list named \"\(sharedTestList)\" and share it (or name another in REMINDERS_MCP_TEST_SHARED_LIST)")
        }

        private func move(_ id: String, from: String = testList, to: String) throws -> [String: Any] {
            try server.call("move_reminder", ["list": from, "id": id, "to_list": to]) as! [String: Any]
        }

        /// Creates a reminder in the test list and runs body with its id.
        /// Afterwards deletes it from every list it might have ended up in,
        /// by each id it had and by its unique title: a copy gets a new id.
        private func withReminder(_ extra: [String: Any] = [:], _ body: (String, inout Set<String>) throws -> Void) throws {
            let name = "test \(UUID().uuidString)"
            var ids: Set<String> = []
            defer {
                for list in [testList, otherTestList, sharedTestList] {
                    let all = (try? server.call("list_reminders", ["list": list, "include_completed": true])) as? [[String: Any]] ?? []
                    let byTitle = all.filter { $0["name"] as? String == name }.compactMap { $0["id"] as? String }
                    for id in ids.union(byTitle) { _ = try? server.call("delete_reminder", ["list": list, "id": id]) }
                }
            }
            let created = try server.call("create_reminder", ["list": testList, "name": name].merging(extra) { $1 }) as! [String: Any]
            let id = created["id"] as! String
            ids.insert(id)
            try body(id, &ids)
        }

        private func expectLocation(_ reminder: [String: Any]?) {
            let location = reminder?["location"] as? [String: Any]
            #expect(location?["title"] as? String == "Somewhere")
            #expect(location?["latitude"] as? Double == 51.5)
            #expect(location?["longitude"] as? Double == -0.12)
            #expect(location?["radius"] as? Double == 150)
            #expect(location?["trigger"] as? String == "arriving")
        }

        @Test func movesBetweenUnsharedLists() throws {
            try requireLists()
            try withReminder(["due": "2030-01-02T09:30", "location": somewhere]) { id, _ in
                _ = try server.setFlagged(id, true)
                let moved = try move(id, to: otherTestList)
                #expect(moved["id"] as? String == id)
                #expect(moved["flagged"] as? Bool == true)
                #expect(moved["due"] as? String == "2030-01-02T09:30:00")
                expectLocation(moved)
                expectLocation(try server.reminders(in: otherTestList)[id])
                #expect(try server.reminders()[id] == nil)
                let stale = try server.failure("update_reminder", ["list": testList, "id": id, "name": "x"])
                #expect(stale.contains("No reminder with id \(id)"))
            }
        }

        // Recurrence is carried over too, but nothing here can set it.
        @Test func copiesIntoASharedListAndBackOut() throws {
            try requireLists()
            try withReminder(["notes": "some notes", "due": "2030-01-02", "location": somewhere]) { id, ids in
                _ = try server.setFlagged(id, true)

                let shared = try move(id, to: sharedTestList)
                let sharedID = try #require(shared["id"] as? String)
                ids.insert(sharedID)
                #expect(sharedID != id, "is \"\(sharedTestList)\" shared?")
                for reminder in [shared, try server.reminders(in: sharedTestList)[sharedID]] {
                    #expect(reminder?["flagged"] as? Bool == true)
                    #expect(reminder?["notes"] as? String == "some notes")
                    #expect(reminder?["due"] as? String == "2030-01-02")
                    #expect(reminder?["allDay"] as? Bool == true)
                    expectLocation(reminder)
                }
                #expect(try server.reminders()[id] == nil)
                #expect(try server.reminders(in: sharedTestList)[id] == nil)
                let found = try server.call("find_reminders", ["flagged": true]) as! [[String: Any]]
                #expect(found.first { $0["id"] as? String == sharedID }?["list"] as? String == sharedTestList)

                let back = try move(sharedID, from: sharedTestList, to: testList)
                let backID = try #require(back["id"] as? String)
                ids.insert(backID)
                #expect(backID != sharedID)
                let listed = try server.reminders()[backID]
                #expect(listed?["flagged"] as? Bool == true)
                #expect(listed?["notes"] as? String == "some notes")
                #expect(listed?["due"] as? String == "2030-01-02")
                expectLocation(listed)
                #expect(try server.reminders(in: sharedTestList)[sharedID] == nil)
            }
        }

        @Test func copiesACompletedTimedReminder() throws {
            try requireLists()
            try withReminder(["due": "2030-01-02T09:30"]) { id, ids in
                _ = try server.call("update_reminder", ["list": testList, "id": id, "completed": true])
                func completed(in list: String, _ id: String) throws -> [String: Any]? {
                    let all = try server.call("list_reminders", ["list": list, "include_completed": true]) as! [[String: Any]]
                    return all.first { $0["id"] as? String == id }
                }

                let shared = try move(id, to: sharedTestList)
                let sharedID = try #require(shared["id"] as? String)
                ids.insert(sharedID)
                #expect(sharedID != id, "is \"\(sharedTestList)\" shared?")
                for reminder in [shared, try completed(in: sharedTestList, sharedID)] {
                    #expect(reminder?["completed"] as? Bool == true)
                    #expect(reminder?["due"] as? String == "2030-01-02T09:30:00")
                    #expect(reminder?["allDay"] as? Bool == false)
                }

                let back = try move(sharedID, from: sharedTestList, to: testList)
                let backID = try #require(back["id"] as? String)
                ids.insert(backID)
                let listed = try completed(in: testList, backID)
                #expect(listed?["completed"] as? Bool == true)
                #expect(listed?["due"] as? String == "2030-01-02T09:30:00")
                #expect(listed?["allDay"] as? Bool == false)
            }
        }

        @Test func movingToItsOwnListKeepsItThere() throws {
            try withReminder { id, _ in
                let moved = try move(id, to: testList)
                #expect(moved["id"] as? String == id)
                #expect(try server.reminders()[id] != nil)
            }
        }

        @Test func rejectsUnknownList() throws {
            try withReminder { id, _ in
                let unknown = "no such list \(UUID().uuidString)"
                let message = try server.failure("move_reminder", ["list": testList, "id": id, "to_list": unknown])
                #expect(message.contains("No list named \"\(unknown)\""))
                #expect(try server.reminders()[id] != nil)
            }
        }

        @Test func rejectsToListWithBeforeOrAfter() throws {
            try requireLists()
            try server.withReminder { sibling in
                try withReminder { id, _ in
                    for key in ["before", "after"] {
                        let message = try server.failure("move_reminder", ["list": testList, "id": id, "to_list": otherTestList, key: sibling["id"]!])
                        #expect(message.contains("exactly one of before, after and to_list"))
                    }
                    #expect(try server.reminders()[id] != nil)
                }
            }
        }

        @Test func updateDoesntMoveBetweenLists() throws {
            try withReminder { id, _ in
                let message = try server.failure("update_reminder", ["list": testList, "id": id, "to_list": otherTestList])
                #expect(message.contains("update_reminder doesn't take to_list (move_reminder takes it)"))
            }
        }
    }
}
