// A reminder's time alert: the alarm at a moment, as opposed to a location
// trigger. When a reminder is given a time, the Reminders app stores it twice,
// as the due date and as an alarm at that moment, and shows the alarm's time
// when there is one. So the two have to move together.
import EventKit
import Foundation

func timeAlarms(_ r: EKReminder) -> [EKAlarm] {
    (r.alarms ?? []).filter { $0.absoluteDate != nil && $0.structuredLocation == nil }
}

/// The local wall-clock time of the reminder's time alert, if it has one.
public func reminderAlert(_ r: EKReminder) -> String? {
    guard let date = timeAlarms(r).compactMap(\.absoluteDate).min() else { return nil }
    return formatNaiveDateTime(Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date))
}

/// Sets the due date the way the Reminders app does: a timed due gets one
/// time alert at that moment, replacing any earlier one, and an all-day or
/// cleared due gets none. Location triggers are left alone. Not saved.
public func setDue(_ r: EKReminder, _ due: DateComponents?) {
    r.dueDateComponents = due
    for alarm in timeAlarms(r) { r.removeAlarm(alarm) }
    guard let due, due.hour != nil, let moment = Calendar.current.date(from: due) else { return }
    r.addAlarm(EKAlarm(absoluteDate: moment))
}
