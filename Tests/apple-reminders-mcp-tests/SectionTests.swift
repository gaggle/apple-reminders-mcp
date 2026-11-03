import Foundation
import Testing

extension EndToEnd {
    @Suite struct SectionTests {
        let server: Server
        init() throws { server = try Server() }

        @Test func newRemindersAreInNoSection() throws {
            try server.withReminder { reminder in
                #expect(reminder["section"] == nil || reminder["section"] is NSNull)
            }
        }

        @Test func movesBetweenSectionsAndOut() throws {
            let sections = try server.sections()
            try #require(sections.count >= 2, "the test list needs two sections")
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                #expect(try server.setSection(id, sections[0])["section"] as? String == sections[0])
                #expect(try server.reminders()[id]?["section"] as? String == sections[0])

                #expect(try server.setSection(id, sections[1])["section"] as? String == sections[1])
                #expect(try server.reminders()[id]?["section"] as? String == sections[1])

                let out = try server.setSection(id, "")
                #expect(out["section"] == nil || out["section"] is NSNull)
                let listed = try server.reminders()[id]
                #expect(listed?["section"] == nil || listed?["section"] is NSNull)
            }
        }

        @Test func otherUpdatesKeepTheSection() throws {
            let sections = try server.sections()
            try #require(!sections.isEmpty, "the test list needs a section")
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                _ = try server.setSection(id, sections[0])
                let renamed = try server.call("update_reminder", ["list": testList, "id": id, "name": "renamed \(id)"]) as! [String: Any]
                #expect(renamed["section"] as? String == sections[0])
            }
        }

        @Test func needsSection() throws {
            try server.withReminder { reminder in
                let message = try server.failure("set_section", ["list": testList, "id": reminder["id"]!])
                #expect(message.contains("missing argument: section"))
            }
        }

        @Test func createAndUpdateDontTakeSection() throws {
            let created = try server.failure("create_reminder", ["list": testList, "name": "never", "section": "X"])
            #expect(created.contains("set_section"))
            try server.withReminder { reminder in
                let updated = try server.failure("update_reminder", ["list": testList, "id": reminder["id"]!, "section": "X"])
                #expect(updated.contains("set_section"))
            }
        }
    }
}
