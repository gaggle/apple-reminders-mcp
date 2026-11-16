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
}
