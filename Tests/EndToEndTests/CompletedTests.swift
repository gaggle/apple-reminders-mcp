import Foundation
import Testing

extension EndToEnd {
    @Suite struct CompletedTests {
        let server: Server
        init() throws { server = try Server() }

        private func day(_ offset: Int) -> String {
            let date = Calendar.current.date(byAdding: .day, value: offset, to: Date())!
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            return f.string(from: date)
        }

        private func completed(since: String) throws -> [[String: Any]] {
            try server.call("find_reminders", ["completed_since": since]) as! [[String: Any]]
        }

        @Test func anOpenReminderHasNoCompletedAt() throws {
            try server.withReminder { reminder in
                #expect(reminder["completed"] as? Bool == false)
                #expect(reminder["completedAt"] == nil)
            }
        }

        @Test func findsWhatWasCompletedSinceADayWithWhen() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                #expect(try completed(since: day(0)).contains { $0["id"] as? String == id } == false)
                let updated = try server.call("update_reminder", ["list": testList, "id": id, "completed": true]) as! [String: Any]
                let at = try #require(updated["completedAt"] as? String)
                #expect(at.hasPrefix(day(0)))

                let found = try #require(try completed(since: day(0)).first { $0["id"] as? String == id })
                #expect(found["completedAt"] as? String == at)
                #expect(found["list"] as? String == testList)
                #expect(try completed(since: day(1)).contains { $0["id"] as? String == id } == false)
            }
        }

        @Test func newestCompletionFirst() throws {
            try server.withReminder { first in
                try server.withReminder { second in
                    for r in [first, second] {
                        _ = try server.call("update_reminder", ["list": testList, "id": r["id"] as! String, "completed": true])
                        Thread.sleep(forTimeInterval: 1.1)
                    }
                    let ids = try completed(since: day(0)).compactMap { $0["id"] as? String }
                    let (a, b) = (ids.firstIndex(of: first["id"] as! String), ids.firstIndex(of: second["id"] as! String))
                    #expect(a != nil && b != nil && b! < a!)
                }
            }
        }

        @Test func refusesASinceItCantRead() throws {
            #expect(try server.failure("find_reminders", ["completed_since": "last week"]).contains("completed_since"))
        }
    }
}
