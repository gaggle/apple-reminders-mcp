import Foundation
import RemindersCore
import Testing

@Suite struct DatesTests {
    @Test func readsADateAndTimeAsWallClockComponents() {
        let comps = dueDateComponents(fromWire: "2026-03-29T02:30", allDay: false)
        #expect(comps?.year == 2026)
        #expect(comps?.month == 3)
        #expect(comps?.day == 29)
        #expect(comps?.hour == 2)
        #expect(comps?.minute == 30)
        #expect(comps?.second == 0)
        #expect(comps?.timeZone == nil)
    }

    @Test func anAllDayDateCarriesNoTime() {
        let comps = dueDateComponents(fromWire: "2026-12-24T00:00:00", allDay: true)
        #expect(comps?.day == 24)
        #expect(comps?.hour == nil)
        #expect(comps?.minute == nil)
        #expect(comps?.second == nil)
    }

    @Test(arguments: ["", "2026-12-24", "tomorrow", "2026-12T10:00", "2026-12-24T10"])
    func rejectsWhatIsntADateAndTime(_ wire: String) {
        #expect(dueDateComponents(fromWire: wire, allDay: false) == nil)
    }

    @Test func formatsComponentsBackToTheWireFormat() {
        let comps = DateComponents(year: 2026, month: 1, day: 5, hour: 9, minute: 7)
        #expect(formatNaiveDateTime(comps) == "2026-01-05T09:07:00")
        #expect(formatNaiveDateTime(DateComponents(hour: 9)) == nil)
    }

    @Test func writesACompletionAsLocalTimeWithItsOffset() {
        let copenhagen = TimeZone(identifier: "Europe/Copenhagen")!
        let date = Date(timeIntervalSince1970: 1797426192) // 2026-12-16T13:03:12Z
        #expect(formatLocalInstant(date, timeZone: copenhagen) == "2026-12-16T14:03:12+01:00")
    }

    @Test func startsASpanAtLocalMidnightOrTheTimeGiven() {
        let copenhagen = TimeZone(identifier: "Europe/Copenhagen")!
        #expect(parseLocalStart("2026-12-10", timeZone: copenhagen).map { formatLocalInstant($0, timeZone: copenhagen) } == "2026-12-10T00:00:00+01:00")
        #expect(parseLocalStart("2026-07-10T08:30", timeZone: copenhagen).map { formatLocalInstant($0, timeZone: copenhagen) } == "2026-07-10T08:30:00+02:00")
    }

    @Test(arguments: ["", "yesterday", "2026-02-30", "2026-12", "2026-12-10T8"])
    func refusesWhatIsntAStart(_ wire: String) {
        #expect(parseLocalStart(wire) == nil)
    }
}
