// Moving a reminder to another list, through ReminderKit.
//
// An iCloud account doesn't allow a move into or out of a shared list; the
// Reminders app copies the reminder there and deletes the original, and so
// does this, in one save, so it's never in both lists or neither. A copy
// gets a new id. EventKit can only move, so it can't do the shared case.
import EventKit
import Foundation

public struct ListMoveRefused: Error, CustomStringConvertible {
    public let description: String
}

@objc protocol RKListMoveStore {
    @objc(fetchListWithObjectID:error:) func fetchList(objectID: NSObject) throws -> NSObject
    @objc(fetchReminderWithObjectID:error:) func fetchReminder(objectID: NSObject) throws -> NSObject
}
@objc protocol RKListMoveSaveRequest {
    @objc(updateList:) func update(list: NSObject) -> NSObject
    @objc(updateReminder:) func update(reminder: NSObject) -> NSObject
    @objc(_copyReminderChangeItem:toListChangeItem:) func copy(reminder: NSObject, to list: NSObject) -> NSObject
    @objc(trackedReminderChangeItems) func trackedReminderChangeItems() -> NSDictionary
    @objc(saveSynchronouslyWithError:) func saveSynchronously() throws
}
@objc protocol RKListMoveListChange {
    @objc(addReminderChangeItem:) func add(reminder: NSObject)
}
@objc protocol RKListMoveReminderChange {
    @objc(removeFromList) func removeFromList()
    @objc(setAlarms:) func setAlarms(_ alarms: [NSObject])
}

/// Moves a reminder to another list and returns its id there: the same id
/// for a move, a new one for a copy. Subtasks and reminders with subtasks
/// are refused, and so, for a copy, are image and file attachments.
public func moveToList(_ reminderID: String, from source: EKCalendar, to target: EKCalendar) throws -> String {
    let ordering = ReminderOrdering(calendar: source)
    // A subtask would leave its parent, and a parent its subtasks.
    guard !ordering.isSubtask(reminderID), !ordering.hasSubtasks(reminderID) else {
        throw ListMoveRefused(description: "Reminders with subtasks, and subtasks, can't be moved to another list.")
    }
    let store = rkStore()
    let storeAPI = rk(store, as: RKListMoveStore.self, "fetchListWithObjectID:error:", "fetchReminderWithObjectID:error:")
    let (from, to, reminder): (NSObject, NSObject, NSObject)
    do {
        from = try storeAPI.fetchList(objectID: ListSections.objectID("REMCDList", source.calendarIdentifier))
        to = try storeAPI.fetchList(objectID: ListSections.objectID("REMCDList", target.calendarIdentifier))
        reminder = try storeAPI.fetchReminder(objectID: ListSections.objectID("REMCDReminder", reminderID))
    } catch {
        rkFail("fetching the reminder and its lists failed: \(error)")
    }
    let request = rk(rkInit("REMSaveRequest", "initWithStore:", store), as: RKListMoveSaveRequest.self,
                     "updateList:", "updateReminder:", "_copyReminderChangeItem:toListChangeItem:",
                     "trackedReminderChangeItems", "saveSynchronouslyWithError:")
    let listChange = request.update(list: to)
    let reminderChange = request.update(reminder: reminder)
    let id: String
    if canMove(from: from, to: to) {
        rk(listChange, as: RKListMoveListChange.self, "addReminderChangeItem:").add(reminder: reminderChange)
        id = reminderID
    } else {
        let storage: NSObject = rkValue(reminder, "storage")
        if optionalValue(storage, "attachments", as: [NSObject].self)?.contains(where: { !$0.isKind(of: rkClass("REMURLAttachment")) }) == true {
            // The copy refers to the original's files, which ReminderKit
            // won't let this process read, so the save would fail anyway.
            throw ListMoveRefused(description: "Reminders with images or files attached can't be moved into or out of a shared list.")
        }
        let copy = request.copy(reminder: reminderChange, to: listChange)
        let copyID: NSObject = rkValue(copy, "objectID")
        guard request.trackedReminderChangeItems().object(forKey: copyID) != nil else { rkFail("the copied reminder isn't part of the save") }
        let copyAPI = rk(copy, as: RKListMoveReminderChange.self, "setAlarms:")
        copyAPI.setAlarms(try alarmsKeepingUIDs(original: storage, copy: rkValue(copy, "storage")))
        rk(reminderChange, as: RKListMoveReminderChange.self, "removeFromList").removeFromList()
        id = (rkValue(copyID, "uuid") as UUID).uuidString
    }
    do { try request.saveSynchronously() } catch { throw ListMoveRefused(description: "Moving the reminder failed: \(error)") }
    return id
}

/// Whether ReminderKit allows a plain move between the two lists, keeping
/// the reminder's id.
private func canMove(from: NSObject, to: NSObject) -> Bool {
    let (fromAccount, toAccount): (NSObject, NSObject) = (rkValue(from, "account"), rkValue(to, "account"))
    guard (rkValue(fromAccount, "objectID") as NSObject).isEqual(rkValue(toAccount, "objectID") as NSObject) else { return false }
    let capabilities: NSObject = rkValue(fromAccount, "capabilities")
    guard rkValue(capabilities, "supportsMoveAcrossLists") as Bool else { return false }
    let shared = [from, to].contains { rkValue($0, "isShared") as Bool || rkValue($0, "isSharedToMe") as Bool }
    return !shared || rkValue(capabilities, "supportsMoveAcrossSharedLists") as Bool
}

/// The copy's alarms with the original's alarm uids. EventKit shows a
/// location trigger as one alarm, stored as a location alarm and a
/// time alarm that share a uid; copying gives each its own, and EventKit
/// would then show the time alarm as an extra one.
private func alarmsKeepingUIDs(original: NSObject, copy: NSObject) throws -> [NSObject] {
    let originals = optionalValue(original, "alarms", as: [NSObject].self) ?? []
    let copies = optionalValue(copy, "alarms", as: [NSObject].self) ?? []
    guard originals.count == copies.count,
          zip(originals, copies).allSatisfy({ (rkValue($0, "trigger") as NSObject).isEqual(rkValue($1, "trigger") as NSObject) })
    else { throw ListMoveRefused(description: "Couldn't copy this reminder's alerts to the other list.") }
    return zip(originals, copies).map { original, copy in
        guard copy.responds(to: NSSelectorFromString("setAlarmUID:")) else { rkFail("\(type(of: copy)) has no alarmUID") }
        let alarm = copy.copy() as! NSObject
        alarm.setValue(optionalValue(original, "alarmUID", as: String.self), forKey: "alarmUID")
        return alarm
    }
}

private func optionalValue<T>(_ object: NSObject, _ key: String, as _: T.Type) -> T? {
    guard object.responds(to: NSSelectorFromString(key)) else { rkFail("\(type(of: object)) has no \(key)") }
    return object.value(forKey: key) as? T
}
