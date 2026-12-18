import Foundation
import Testing

// The Reminders app stores a time twice, as the due date and as an alarm at
// that moment, and shows the alarm's time. A due date changed without its
// alarm keeps showing, and alerting at, the old time.
extension EndToEnd {
    @Suite struct AlertTests {
        let server: Server
        init() throws { server = try Server() }

        private func update(_ id: Any, _ arguments: [String: Any]) throws -> [String: Any] {
            try server.call("update_reminder", ["list": testList, "id": id].merging(arguments) { $1 }) as! [String: Any]
        }

        @Test func aTimedDueAlertsAtThatTime() throws {
            try server.withReminder(["due": "2030-01-02T09:30"]) { reminder in
                #expect(reminder["alert"] as? String == "2030-01-02T09:30:00")
                let listed = try server.reminders()[reminder["id"] as! String]
                #expect(listed?["alert"] as? String == "2030-01-02T09:30:00")
            }
        }

        @Test func retimingMovesTheAlert() throws {
            try server.withReminder(["due": "2030-01-02T09:30"]) { reminder in
                let id = reminder["id"]!
                let retimed = try update(id, ["due": "2030-01-02T15:45"])
                #expect(retimed["due"] as? String == "2030-01-02T15:45:00")
                #expect(retimed["alert"] as? String == "2030-01-02T15:45:00")
                let listed = try server.reminders()[id as! String]
                #expect(listed?["alert"] as? String == "2030-01-02T15:45:00")
            }
        }

        @Test func timingAnUntimedReminderAddsTheAlert() throws {
            try server.withReminder { reminder in
                #expect(reminder["alert"] == nil)
                let timed = try update(reminder["id"]!, ["due": "2030-01-02T15:45"])
                #expect(timed["alert"] as? String == "2030-01-02T15:45:00")
            }
        }

        @Test func anAllDayDueHasNoAlert() throws {
            try server.withReminder(["due": "2030-01-02"]) { reminder in
                #expect(reminder["alert"] == nil)
            }
            try server.withReminder(["due": "2030-01-02T09:30"]) { reminder in
                let allDay = try update(reminder["id"]!, ["due": "2030-01-03"])
                #expect(allDay["due"] as? String == "2030-01-03")
                #expect(allDay["alert"] == nil)
            }
        }

        @Test func clearingTheDueRemovesTheAlert() throws {
            try server.withReminder(["due": "2030-01-02T09:30"]) { reminder in
                let cleared = try update(reminder["id"]!, ["due": ""])
                #expect(cleared["due"] == nil)
                #expect(cleared["alert"] == nil)
            }
        }

        @Test func otherUpdatesKeepTheAlert() throws {
            try server.withReminder(["due": "2030-01-02T09:30"]) { reminder in
                let renamed = try update(reminder["id"]!, ["name": "renamed \(UUID().uuidString)"])
                #expect(renamed["alert"] as? String == "2030-01-02T09:30:00")
            }
        }

        @Test func retimingKeepsTheLocationTrigger() throws {
            try server.withReminder(["due": "2030-01-02T09:30", "location": somewhere]) { reminder in
                let retimed = try update(reminder["id"]!, ["due": "2030-01-02T15:45"])
                #expect((retimed["location"] as? [String: Any])?["title"] as? String == "Somewhere")
                #expect(retimed["alert"] as? String == "2030-01-02T15:45:00")
            }
        }
    }
}
