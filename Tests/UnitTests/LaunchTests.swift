import ServerInterface
import Testing

@Suite struct LaunchTests {
    @Test func usesReminderKitUnlessToldNotTo() {
        #expect(parseLaunch([]) == .run(reminderKit: true))
        #expect(parseLaunch(["--no-reminderkit"]) == .run(reminderKit: false))
    }

    @Test func rejectsWhatItDoesntKnow() {
        #expect(parseLaunch(["--only-public"]) == .invalid("--only-public"))
        #expect(parseLaunch(["--no-reminderkit", "extra"]) == .invalid("extra"))
    }
}
