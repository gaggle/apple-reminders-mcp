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

    @Test func asksForHelp() {
        #expect(parseLaunch(["--help"]) == .help)
        #expect(parseLaunch(["-h"]) == .help)
        #expect(parseLaunch(["--no-reminderkit", "--help"]) == .help)
    }

    @Test func theHelpNamesEveryOption() {
        for option in ["--no-reminderkit", "--help"] { #expect(helpText.contains(option)) }
    }
}
