import Foundation
import Testing

let somewhere: [String: Any] = ["title": "Somewhere", "latitude": 51.5, "longitude": -0.12, "radius": 150]

extension EndToEnd {
    @Suite struct LocationTests {
        let server: Server
        init() throws { server = try Server() }

        @Test func newRemindersHaveNoLocation() throws {
            try server.withReminder { reminder in
                #expect(reminder["location"] == nil)
            }
        }

        @Test func createsWithLocation() throws {
            try server.withReminder(["location": somewhere]) { reminder in
                let location = try #require(reminder["location"] as? [String: Any])
                #expect(location["title"] as? String == "Somewhere")
                #expect(location["latitude"] as? Double == 51.5)
                #expect(location["longitude"] as? Double == -0.12)
                #expect(location["radius"] as? Double == 150)
                #expect(location["trigger"] as? String == "arriving")
                let listed = try server.reminders()[reminder["id"] as! String]
                #expect((listed?["location"] as? [String: Any])?["title"] as? String == "Somewhere")
            }
        }

        @Test func replacesAndRemovesLocation() throws {
            try server.withReminder(["location": somewhere]) { reminder in
                let id = reminder["id"] as! String
                let leaving = somewhere.merging(["title": "Elsewhere", "trigger": "leaving"]) { $1 }
                let replaced = try server.call("update_reminder", ["list": testList, "id": id, "location": leaving]) as! [String: Any]
                let location = try #require(replaced["location"] as? [String: Any])
                #expect(location["title"] as? String == "Elsewhere")
                #expect(location["trigger"] as? String == "leaving")

                let removed = try server.call("update_reminder", ["list": testList, "id": id, "location": NSNull()]) as! [String: Any]
                #expect(removed["location"] == nil)
            }
        }

        @Test func otherUpdatesKeepTheLocation() throws {
            try server.withReminder(["location": somewhere]) { reminder in
                let id = reminder["id"] as! String
                let renamed = try server.call("update_reminder", ["list": testList, "id": id, "name": "renamed \(id)"]) as! [String: Any]
                #expect((renamed["location"] as? [String: Any])?["title"] as? String == "Somewhere")
            }
        }

        @Test func rejectsLocationWithoutCoordinates() throws {
            try server.withReminder { reminder in
                let message = try server.failure("update_reminder", ["list": testList, "id": reminder["id"]!, "location": ["title": "Nowhere"]])
                #expect(message.contains("latitude"))
            }
        }
    }

    @Suite struct FindTests {
        let server: Server
        init() throws { server = try Server() }

        private func found(_ arguments: [String: Any]) throws -> [String: [String: Any]] {
            let all = try server.call("find_reminders", arguments) as! [[String: Any]]
            return Dictionary(uniqueKeysWithValues: all.map { ($0["id"] as! String, $0) })
        }

        @Test func findsFlaggedAndLocatedAcrossLists() throws {
            try server.withReminder { flagged in
                _ = try server.setFlagged(flagged["id"]!, true)
                try server.withReminder(["location": somewhere]) { located in
                    try server.withReminder { plain in
                        let (f, l, p) = (flagged["id"] as! String, located["id"] as! String, plain["id"] as! String)

                        let byFlag = try found(["flagged": true])
                        #expect(byFlag[f]?["list"] as? String == testList)
                        #expect(byFlag[l] == nil && byFlag[p] == nil)

                        let byLocation = try found(["has_location": true])
                        #expect((byLocation[l]?["location"] as? [String: Any])?["title"] as? String == "Somewhere")
                        #expect(byLocation[f] == nil && byLocation[p] == nil)
                    }
                }
            }
        }

        @Test func bothFiltersMeanBoth() throws {
            try server.withReminder(["location": somewhere]) { both in
                _ = try server.setFlagged(both["id"]!, true)
                try server.withReminder { flaggedOnly in
                    _ = try server.setFlagged(flaggedOnly["id"]!, true)
                    let result = try found(["flagged": true, "has_location": true])
                    #expect(result[both["id"] as! String] != nil)
                    #expect(result[flaggedOnly["id"] as! String] == nil)
                }
            }
        }

        @Test func completedOnlyWhenAsked() throws {
            try server.withReminder { reminder in
                let id = reminder["id"] as! String
                _ = try server.setFlagged(id, true)
                _ = try server.call("update_reminder", ["list": testList, "id": id, "completed": true])
                #expect(try found(["flagged": true])[id] == nil)
                #expect(try found(["flagged": true, "include_completed": true])[id] != nil)
            }
        }

        @Test func needsAFilter() throws {
            #expect(try server.failure("find_reminders", [:]).contains("flagged"))
        }
    }
}
