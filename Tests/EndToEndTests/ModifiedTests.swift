import Foundation
import Testing

extension EndToEnd {
    @Suite struct ModifiedTests {
        let server: Server
        init() throws { server = try Server() }

        private func read(_ id: String) throws -> [String: Any] {
            let all = try server.call("list_reminders", ["list": testList, "include_completed": true]) as! [[String: Any]]
            return try #require(all.first { $0["id"] as? String == id })
        }

        private func modifiedAfter(_ change: [String: Any], on reminder: [String: Any]) throws -> (String, String) {
            let id = reminder["id"] as! String
            let before = try #require(try read(id)["modifiedAt"] as? String)
            Thread.sleep(forTimeInterval: 1.1)
            var args = change
            args["list"] = testList
            args["id"] = id
            _ = try server.call("update_reminder", args)
            let after = try #require(try read(id)["modifiedAt"] as? String)
            return (before, after)
        }

        @Test func aNewReminderSaysWhenItWasChanged() throws {
            try server.withReminder { reminder in
                #expect(reminder["modifiedAt"] as? String != nil)
            }
        }

        @Test func readingLeavesItAlone() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                let first = try read(id)["modifiedAt"] as? String
                Thread.sleep(forTimeInterval: 1.1)
                #expect(try read(id)["modifiedAt"] as? String == first)
            }
        }

        @Test func aRenameMovesIt() throws {
            try server.withReminder { reminder in
                let (before, after) = try modifiedAfter(["name": "renamed by ModifiedTests"], on: reminder)
                #expect(after > before)
            }
        }

        @Test func aNewDueTimeMovesIt() throws {
            try server.withReminder { reminder in
                let (before, after) = try modifiedAfter(["due": "2030-01-02T09:00"], on: reminder)
                #expect(after > before)
            }
        }

        @Test func completingMovesIt() throws {
            try server.withReminder { reminder in
                let (before, after) = try modifiedAfter(["completed": true], on: reminder)
                #expect(after > before)
            }
        }
        // Flags and sections are ReminderKit's, not EventKit's.
        @Test func aFlagMovesIt() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                let before = try #require(try read(id)["modifiedAt"] as? String)
                Thread.sleep(forTimeInterval: 1.1)
                _ = try server.setFlagged(id, true)
                let after = try #require(try read(id)["modifiedAt"] as? String)
                #expect(after > before)
            }
        }

        // A section lives on the list, not on the reminder, so moving a
        // reminder between sections is no change to it.
        @Test func aSectionLeavesItAlone() throws {
            let sections = try server.sections()
            try #require(!sections.isEmpty, "the test list needs a section")
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                let before = try #require(try read(id)["modifiedAt"] as? String)
                Thread.sleep(forTimeInterval: 1.1)
                _ = try server.setSection(id, sections[0])
                #expect(try read(id)["modifiedAt"] as? String == before)
            }
        }

        @Test func idleForAMinuteLeavesItAlone() throws {
            try server.withReminder(["due": "2030-01-02T09:00"]) { reminder in
                let id = reminder["id"] as! String
                let first = try read(id)["modifiedAt"] as? String
                Thread.sleep(forTimeInterval: 60)
                #expect(try read(id)["modifiedAt"] as? String == first)
            }
        }
    }
}
