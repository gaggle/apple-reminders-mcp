import Testing

extension EndToEnd {
    @Suite struct FlaggedTests {
        let server: Server
        init() throws { server = try Server() }

        @Test func newRemindersAreUnflagged() throws {
            try server.withReminder { reminder in
                #expect(reminder["flagged"] as? Bool == false)
            }
        }

        @Test func flagsAndUnflags() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                let flagged = try server.setFlagged(id, true)
                #expect(flagged["flagged"] as? Bool == true)
                let listedFlagged = try server.reminders()[id]
                #expect(listedFlagged?["flagged"] as? Bool == true)

                let unflagged = try server.setFlagged(id, false)
                #expect(unflagged["flagged"] as? Bool == false)
                let listedUnflagged = try server.reminders()[id]
                #expect(listedUnflagged?["flagged"] as? Bool == false)
            }
        }

        @Test func needsFlagged() throws {
            try server.withReminder { reminder in
                let message = try server.failure("set_flagged", ["list": testList, "id": reminder["id"]!])
                #expect(message.contains("missing argument: flagged"))
            }
        }

        @Test func createAndUpdateDontTakeFlagged() throws {
            let created = try server.failure("create_reminder", ["list": testList, "name": "never", "flagged": true])
            #expect(created.contains("set_flagged"))
            try server.withReminder { reminder in
                let updated = try server.failure("update_reminder", ["list": testList, "id": reminder["id"]!, "flagged": true])
                #expect(updated.contains("set_flagged"))
            }
        }

        @Test func otherUpdatesKeepTheFlag() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                _ = try server.setFlagged(id, true)
                let renamed = try server.call("update_reminder", ["list": testList, "id": id, "name": "renamed \(id)"]) as! [String: Any]
                #expect(renamed["flagged"] as? Bool == true)
            }
        }
    }
}
