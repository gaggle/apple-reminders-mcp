import Testing

extension EndToEnd {
    /// The server started with --no-reminderkit: EventKit only.
    @Suite struct NoReminderKitTests {
        let server: Server
        init() throws { server = try Server(arguments: ["--no-reminderkit"]) }

        @Test func offersOnlyWhatEventKitCanDo() throws {
            try #expect(try server.toolNames() == [
                "list_lists", "list_reminders", "find_reminders", "create_reminder", "update_reminder", "delete_reminder",
            ])
        }

        @Test func theOtherToolsArentCallable() throws {
            try server.withReminder { reminder in
                for (tool, extra) in [("set_flagged", ["flagged": true]), ("set_section", ["section": "A"]),
                                      ("move_reminder", ["to_list": testList])] as [(String, [String: Any])] {
                    let arguments = ["list": testList, "id": reminder["id"]!].merging(extra) { $1 }
                    try #expect(try server.failure(tool, arguments).contains("unknown tool"))
                }
            }
        }

        @Test func createsUpdatesListsAndDeletes() throws {
            try server.withReminder(["notes": "a note", "due": "2030-01-02"]) { reminder in
                let id = reminder["id"] as! String
                #expect(reminder["due"] as? String == "2030-01-02")
                // Not known without ReminderKit, so not reported at all.
                #expect(reminder["flagged"] == nil)
                #expect(reminder["section"] == nil)

                let updated = try server.call("update_reminder", ["list": testList, "id": id, "completed": true]) as! [String: Any]
                #expect(updated["completed"] as? Bool == true)
                try #expect(try server.reminders()[id] == nil)
                let all = try server.call("list_reminders", ["list": testList, "include_completed": true]) as! [[String: Any]]
                #expect(all.contains { $0["id"] as? String == id })
            }
        }

        @Test func listsComeWithoutSectionsOrSorting() throws {
            let lists = try server.call("list_lists", [:]) as! [[String: Any]]
            let list = try #require(lists.first { $0["name"] as? String == testList })
            #expect(list["sections"] == nil)
            #expect(list["sorting"] == nil)
        }

        @Test func listsRemindersOldestFirst() throws {
            try server.withReminders(3) { reminders in
                let ids = reminders.map { $0["id"] as! String }
                try #expect(try server.order(of: ids) == ids)
            }
        }

        @Test func findsLocatedRemindersOnly() throws {
            let home: [String: Any] = ["title": "Home", "latitude": 55.6761, "longitude": 12.5683]
            try server.withReminder(["location": home]) { reminder in
                let found = try server.call("find_reminders", ["has_location": true]) as! [[String: Any]]
                let mine = try #require(found.first { $0["id"] as? String == reminder["id"] as? String })
                #expect(mine["list"] as? String == testList)
                #expect(mine["flagged"] == nil)
            }
            try #expect(try server.failure("find_reminders", ["flagged": true]).contains("doesn't take flagged"))
            try #expect(try server.failure("find_reminders", [:]).contains("has_location"))
        }
    }
}
