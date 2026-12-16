import Foundation
import AppIntents

// v1.46.0 Siri and Shortcuts.
//   "Add to Mum Brain"              - Siri asks "What's the job?" and saves the answer without opening the app.
//   "What's on today in Mum Brain"  - Siri reads out today's events and jobs still to do.
// The phrases also show up in the Shortcuts app and Spotlight, and can go on the Action Button.
//
// New jobs wait in the shared App Group ("siriAdds") until the app next opens; the app then reads any day
// or time in them the same way as the Brain dump box ("Dentist Friday 3pm" lands on Friday at 3pm).
// "What's on today" reads the widget's copy of the list, so it also works without opening the app.

enum SiriStore {
    static let group = "group.com.gmoghul.mumbrainsorted"

    static var appName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? "the app"
    }

    static func add(_ text: String) {
        guard let d = UserDefaults(suiteName: group) else { return }
        var adds = (d.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        adds.append(["t": text, "at": Date().timeIntervalSince1970])
        d.set(adds, forKey: "siriAdds")
    }

    static func todayKey() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // "A", "A and B", "A, B and C"
    static func list(_ items: [String]) -> String {
        if items.count <= 1 { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + items.last!
    }

    static func todaySummary() -> String {
        guard let s = UserDefaults(suiteName: group)?.string(forKey: "widget"),
              let data = s.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let days = root["days"] as? [[String: Any]],
              let day = days.first(where: { ($0["d"] as? String) == todayKey() }) else {
            return "I can't see today's list yet. Open \(appName) once, then ask me again."
        }
        let all = (day["jobs"] as? [[String: Any]]) ?? []
        let label: ([String: Any]) -> String = { j in
            let t = (j["t"] as? String) ?? ""
            let tm = (j["tm"] as? String) ?? ""
            return tm.isEmpty ? t : "\(t) at \(tm)"
        }
        let events = all.filter { ($0["ev"] as? Bool) == true }
        let jobs = all.filter { ($0["ev"] as? Bool) != true }
        let left = jobs.filter { ($0["done"] as? Bool) != true }
        // the app sends at most 14 jobs a day; "n" and "nd" are the real totals
        var leftCount = left.count
        if let n = day["n"] as? Int, let nd = day["nd"] as? Int { leftCount = max(leftCount, n - nd) }

        var out: [String] = []
        if !events.isEmpty {
            let names = events.prefix(4).map(label)
            let more = events.count - names.count
            out.append((events.count == 1 ? "There's one event: " : "There are \(events.count) events: ")
                       + list(Array(names) + (more > 0 ? ["\(more) more"] : [])) + ".")
        }
        if leftCount == 0 {
            out.append(jobs.isEmpty ? "No jobs on the list today. Enjoy it." : "All of today's jobs are done. Nice work!")
        } else {
            let names = left.prefix(5).map(label)
            let more = leftCount - names.count
            out.append((leftCount == 1 ? "You've got one job today: " : "You've got \(leftCount) jobs today: ")
                       + list(Array(names) + (more > 0 ? ["\(more) more"] : [])) + ".")
        }
        return out.joined(separator: " ")
    }
}

@available(iOS 16.0, *)
struct AddJobIntent: AppIntent {
    static var title: LocalizedStringResource = "Add a job"
    static var description = IntentDescription("Adds a job to your brain dump. Say a day or time to put it straight on that day, like “Dentist for Adam Friday 3pm”.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Job", requestValueDialog: IntentDialog("What's the job?"))
    var job: String

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = job.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            return .result(dialog: "I didn't catch that. Try again when you're ready.")
        }
        SiriStore.add(t)
        return .result(dialog: "Got it. \(t), added.")
    }
}

@available(iOS 16.0, *)
struct TodayIntent: AppIntent {
    static var title: LocalizedStringResource = "What's on today"
    static var description = IntentDescription("Reads out today's events and the jobs still to do.")
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: IntentDialog(stringLiteral: SiriStore.todaySummary()))
    }
}

@available(iOS 16.0, *)
struct MumBrainShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        // v1.81.3: "Add to …" phrases were taken out - Siri took "add … to Mum Brain" as its own Reminders command
        // ("I didn't find a Mum Brain list") or Phone. v1.81.5: "Add (a) job to …" back on trial now Siri hears
        // the user properly (retrained voice); the app-name-first phrases stay as the reliable ones.
        AppShortcut(intent: AddJobIntent(), phrases: [
            "Add a job to \(.applicationName)",
            "Add job to \(.applicationName)",
            "Add to \(.applicationName)",
            "\(.applicationName) new job",
            "\(.applicationName) add a job",
            "New job in \(.applicationName)",
            "New \(.applicationName) job",
            "Dump it in \(.applicationName)",
            "Brain dump in \(.applicationName)",
            "Jot a job in \(.applicationName)"
        ], shortTitle: "Add a job", systemImageName: "plus.circle")
        AppShortcut(intent: TodayIntent(), phrases: [
            "What's on today in \(.applicationName)",
            "What's on in \(.applicationName)",
            "What have I got today in \(.applicationName)",
            "\(.applicationName) today"
        ], shortTitle: "What's on today", systemImageName: "sun.max")
    }
}
