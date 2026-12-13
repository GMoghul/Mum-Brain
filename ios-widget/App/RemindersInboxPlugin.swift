import Foundation
import Capacitor
import EventKit

// v1.82.0 Reminders inbox (the Things / OmniFocus way of using Siri).
// "Hey Siri, remind me to buy nappies" saves to the iPhone's default Reminders list. If that list is the app's own
// list ("Mum Brain", name passed in from the app's BRAND block), the app collects anything in it when it opens,
// adds it to the Brain dump, then deletes it from Reminders. No app name to say, so no mix-up with a contact called "Mum".
//
//   status(name)  -> access ("full", "none", "denied", "writeOnly"), hasList, isDefault
//   setup(name)   -> asks for Reminders access (once) and makes the list if it isn't there yet
//   peek(name)    -> the unfinished reminders in the list, as JSON [{id, t, n, d, tm, al, at}]
//   remove(ids)   -> deletes those reminders once the app has saved them as jobs
@objc(RemindersInboxPlugin)
public class RemindersInboxPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "RemindersInboxPlugin"
    public let jsName = "RemindersInbox"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setup", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "peek", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "remove", returnType: CAPPluginReturnPromise)
    ]

    private var store = EKEventStore()

    private func access() -> String {
        let s = EKEventStore.authorizationStatus(for: .reminder)
        if s == .notDetermined { return "none" }
        if s == .denied || s == .restricted { return "denied" }
        if #available(iOS 17.0, *) {
            if s == .fullAccess { return "full" }
            if s == .writeOnly { return "writeOnly" }
            return "denied"
        }
        return s == .authorized ? "full" : "denied"
    }

    // v1.83.0: a list can go by several names (the shopping list may be "Shopping", "Shopping list" or "Groceries");
    // the first name is the one used if the app has to make it
    private func names(_ call: CAPPluginCall) -> [String] {
        let a = (call.getArray("names") ?? []).compactMap { $0 as? String }.filter { !$0.isEmpty }
        return a.isEmpty ? [call.getString("name") ?? "Mum Brain"] : a
    }

    private func list(_ want: [String]) -> EKCalendar? {
        let cals = store.calendars(for: .reminder)
        for n in want.map({ $0.lowercased() }) {
            if let c = cals.first(where: { $0.title.trimmingCharacters(in: .whitespaces).lowercased() == n }) { return c }
        }
        return nil
    }

    private func statusDict(_ name: [String]) -> [String: Any] {
        let a = access()
        guard a == "full" else { return ["access": a, "hasList": false, "isDefault": false] }
        let cal = list(name)
        let def = store.defaultCalendarForNewReminders()
        return ["access": a, "hasList": cal != nil,
                "isDefault": cal != nil && def?.calendarIdentifier == cal?.calendarIdentifier]
    }

    @objc func status(_ call: CAPPluginCall) {
        let name = names(call)
        store = EKEventStore() // fresh, so a default list changed in iPhone Settings shows straight away
        call.resolve(statusDict(name))
    }

    @objc func setup(_ call: CAPPluginCall) {
        let name = names(call)
        let finish: (Bool) -> Void = { [weak self] granted in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.store = EKEventStore()
                guard granted, self.access() == "full" else { call.resolve(self.statusDict(name)); return }
                if self.list(name) == nil {
                    let cal = EKCalendar(for: .reminder, eventStore: self.store)
                    cal.title = name[0]
                    cal.cgColor = UIColor(red: 0.55, green: 0.47, blue: 0.80, alpha: 1).cgColor // soft lilac
                    let sources = self.store.sources
                    cal.source = self.store.defaultCalendarForNewReminders()?.source
                        ?? sources.first { $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud") }
                        ?? sources.first { $0.sourceType == .local }
                        ?? sources.first
                    do { try self.store.saveCalendar(cal, commit: true) }
                    catch { call.resolve(self.statusDict(name).merging(["error": error.localizedDescription]) { a, _ in a }); return }
                }
                call.resolve(self.statusDict(name))
            }
        }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToReminders { granted, _ in finish(granted) }
        } else {
            store.requestAccess(to: .reminder) { granted, _ in finish(granted) }
        }
    }

    @objc func peek(_ call: CAPPluginCall) {
        let name = names(call)
        store = EKEventStore()
        guard access() == "full", let cal = list(name) else { call.resolve(["items": "[]"]); return }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [cal])
        store.fetchReminders(matching: pred) { reminders in
            var out: [[String: Any]] = []
            for r in reminders ?? [] {
                let t = (r.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { continue }
                // v1.82.1: "remind me when I get home" needs Reminders' location alert, which the app can't do - leave it there
                if (r.alarms ?? []).contains(where: { $0.structuredLocation != nil || $0.proximity != .none }) { continue }
                var it: [String: Any] = ["id": r.calendarItemIdentifier, "t": t,
                                         "at": (r.creationDate ?? Date()).timeIntervalSince1970]
                var note = (r.notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if let u = r.url?.absoluteString { note = note.isEmpty ? u : note + "\n" + u }
                if !note.isEmpty { it["n"] = note }
                if let c = r.dueDateComponents, let y = c.year, let m = c.month, let d = c.day {
                    it["d"] = String(format: "%04d-%02d-%02d", y, m, d)
                    if let h = c.hour {
                        it["tm"] = String(format: "%02d:%02d", h, c.minute ?? 0)
                        if r.hasAlarms { it["al"] = true } // "remind me at 5pm…" keeps its alert as an at-time alarm
                    }
                }
                out.append(it)
            }
            let data = (try? JSONSerialization.data(withJSONObject: out)) ?? Data("[]".utf8)
            call.resolve(["items": String(data: data, encoding: .utf8) ?? "[]"])
        }
    }

    @objc func remove(_ call: CAPPluginCall) {
        let ids = (call.getArray("ids") ?? []).compactMap { $0 as? String }
        guard access() == "full" else { call.resolve(["removed": 0]); return }
        var n = 0
        for id in ids {
            if let r = store.calendarItem(withIdentifier: id) as? EKReminder {
                do { try store.remove(r, commit: false); n += 1 } catch {}
            }
        }
        do { try store.commit() } catch {}
        call.resolve(["removed": n])
    }
}
