import Foundation
import Capacitor
import EventKit
import UIKit

// v1.87.0 Calendar peek: shows the iPhone's own calendar events (iCloud, Google, Outlook, work…) alongside
// Mum Brain's, so mums can plan jobs around them without typing them in again. Read only: nothing is ever
// added, changed or copied into the user's calendars.
//
//   status()               -> access ("full", "none", "denied", "writeOnly")
//   setup()                -> asks for Calendars access (once), then the same as status()
//   calendars()            -> the event calendars, as JSON [{id, t (title), c (hex colour), s (account)}]
//   events(from, to, off)  -> events between two "yyyy-MM-dd" days, leaving out calendars in off (ids),
//                             as JSON [{id, cal, t, d, e, tm, et, ad (all day), loc}]
@objc(CalendarPeekPlugin)
public class CalendarPeekPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "CalendarPeekPlugin"
    public let jsName = "CalendarPeek"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setup", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "calendars", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "events", returnType: CAPPluginReturnPromise)
    ]

    private var store = EKEventStore()

    private func access() -> String {
        let s = EKEventStore.authorizationStatus(for: .event)
        if s == .notDetermined { return "none" }
        if s == .denied || s == .restricted { return "denied" }
        if #available(iOS 17.0, *) {
            if s == .fullAccess { return "full" }
            if s == .writeOnly { return "writeOnly" }
            return "denied"
        }
        return s == .authorized ? "full" : "denied"
    }

    private func json(_ o: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return "[]" }
        return s
    }

    private func hex(_ cg: CGColor?) -> String {
        guard let cg = cg, let c = UIColor(cgColor: cg).cgColor.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let p = c.components, p.count >= 3 else { return "#8E9AAF" }
        return String(format: "#%02X%02X%02X", Int(round(p[0] * 255)), Int(round(p[1] * 255)), Int(round(p[2] * 255)))
    }

    @objc func status(_ call: CAPPluginCall) {
        call.resolve(["access": access()])
    }

    @objc func setup(_ call: CAPPluginCall) {
        let done: (Bool) -> Void = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.store = EKEventStore()
                call.resolve(["access": self.access()])
            }
        }
        if #available(iOS 17.0, *) {
            store.requestFullAccessToEvents { granted, _ in done(granted) }
        } else {
            store.requestAccess(to: .event) { granted, _ in done(granted) }
        }
    }

    @objc func calendars(_ call: CAPPluginCall) {
        store = EKEventStore()
        guard access() == "full" else { call.resolve(["items": "[]"]); return }
        let out: [[String: Any]] = store.calendars(for: .event).map {
            ["id": $0.calendarIdentifier, "t": $0.title, "c": hex($0.cgColor), "s": $0.source?.title ?? ""]
        }
        call.resolve(["items": json(out)])
    }

    @objc func events(_ call: CAPPluginCall) {
        guard access() == "full" else { call.resolve(["items": "[]"]); return }
        let off = Set((call.getArray("off") ?? []).compactMap { $0 as? String })
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_GB")
        f.timeZone = TimeZone.current; f.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter(); tf.calendar = f.calendar; tf.locale = f.locale; tf.timeZone = TimeZone.current; tf.dateFormat = "HH:mm"
        guard let from = f.date(from: call.getString("from") ?? ""), let toDay = f.date(from: call.getString("to") ?? ""),
              let to = Calendar.current.date(byAdding: .day, value: 1, to: toDay) else { call.resolve(["items": "[]"]); return }
        let cals = store.calendars(for: .event).filter { !off.contains($0.calendarIdentifier) }
        if cals.isEmpty { call.resolve(["items": "[]"]); return }
        let found = store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: cals))
        var out: [[String: Any]] = []
        for e in found {
            let title = (e.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let s = e.startDate, let en = e.endDate, !title.isEmpty else { continue }
            var it: [String: Any] = ["id": (e.calendarItemIdentifier) + "@" + String(Int(s.timeIntervalSince1970)),
                                     "cal": e.calendar.calendarIdentifier, "t": title, "d": f.string(from: s)]
            if e.isAllDay {
                it["ad"] = true
                // an all-day event ends at midnight after its last day
                let last = Calendar.current.date(byAdding: .second, value: -1, to: en) ?? en
                let ld = f.string(from: last); if ld > f.string(from: s) { it["e"] = ld }
            } else {
                it["tm"] = tf.string(from: s)
                let last = Calendar.current.date(byAdding: .second, value: -1, to: en) ?? en
                let ld = f.string(from: last)
                if ld > f.string(from: s) { it["e"] = ld }
                it["et"] = tf.string(from: en)
            }
            if let l = e.location?.trimmingCharacters(in: .whitespacesAndNewlines), !l.isEmpty { it["loc"] = l }
            out.append(it)
        }
        call.resolve(["items": json(out)])
    }
}
