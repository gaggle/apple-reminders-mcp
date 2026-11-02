// Location reminders ("when I arrive home"), through EventKit: an alarm with
// a structured location and a proximity. Reminders shows one per reminder.
import CoreLocation
import EventKit
import Foundation

public struct LocationJSON: Codable {
    public let title: String
    public let latitude: Double?
    public let longitude: Double?
    /// Meters; nil leaves it to Reminders' default.
    public let radius: Double?
    /// "arriving" or "leaving".
    public let trigger: String?

    public init(title: String, latitude: Double?, longitude: Double?, radius: Double?, trigger: String?) {
        (self.title, self.latitude, self.longitude, self.radius, self.trigger) = (title, latitude, longitude, radius, trigger)
    }
}

public let locationTriggers = ["arriving", "leaving"]

private func locationAlarms(_ r: EKReminder) -> [EKAlarm] {
    (r.alarms ?? []).filter { $0.structuredLocation != nil }
}

/// The reminder's location trigger, if it has one.
public func reminderLocation(_ r: EKReminder) -> LocationJSON? {
    guard let alarm = locationAlarms(r).first, let place = alarm.structuredLocation else { return nil }
    let trigger: String? = switch alarm.proximity {
    case .enter: "arriving"
    case .leave: "leaving"
    default: nil
    }
    // EventKit reports a missing radius as 0.
    return LocationJSON(title: place.title ?? "",
                        latitude: place.geoLocation?.coordinate.latitude,
                        longitude: place.geoLocation?.coordinate.longitude,
                        radius: place.radius > 0 ? place.radius : nil,
                        trigger: trigger)
}

/// Replaces the reminder's location trigger, or removes it when nil. Not saved.
public func setLocation(_ r: EKReminder, _ location: LocationJSON?) {
    for alarm in locationAlarms(r) { r.removeAlarm(alarm) }
    guard let location else { return }
    let place = EKStructuredLocation(title: location.title)
    if let latitude = location.latitude, let longitude = location.longitude {
        place.geoLocation = CLLocation(latitude: latitude, longitude: longitude)
    }
    if let radius = location.radius { place.radius = radius }
    let alarm = EKAlarm()
    alarm.structuredLocation = place
    alarm.proximity = location.trigger == "leaving" ? .leave : .enter
    r.addAlarm(alarm)
}
