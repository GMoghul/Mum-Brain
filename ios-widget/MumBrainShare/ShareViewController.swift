// v1.47.0 Share sheet: "Mum Brain" in the iPhone's Share menu (Safari, WhatsApp, Mail, Notes, Messages…).
// Shows a small card: the job (editable), any extra text and link underneath, and where it goes
// (Brain dump, Today, Tomorrow or Shopping). Saving puts it in the shared App Group ("siriAdds", the same
// queue Siri uses); the app picks it up the next time it opens. Nothing leaves the phone.
//
// v1.69.0 Screenshots and photos (school letters, party invites): the phone reads the words itself
// (Apple's Vision text reader, on the phone, nothing uploaded), finds sentences with a day in them and
// offers them as a tick list of jobs with their dates. Untick, edit, change a date, then Save.
// Dated jobs go on their day; undated ones go to Brain dump. The picture is not kept: the words it read
// go in each job's details instead.
//
// v1.85.0 Events as well as jobs: things that happen on a day (pyjama day, early pick-up, a party, the plumber
// coming) are offered as events for the calendar, and things to do (send £1, return a form) as jobs, in two
// sections. "Pyjama day this Friday, £1 donation please" gives both: the event and "Send £1 for pyjama day".
// Each one can be switched between job and event before saving.

import UIKit
import SwiftUI
import UniformTypeIdentifiers
import Vision
import ImageIO

let appGroup = "group.com.gmoghul.mumbrainsorted"

struct Pick: Identifiable {
    let id = UUID()
    var on: Bool
    var title: String
    var date: Date?
    var hasTime: Bool
    var isEvent: Bool = false
}

final class ShareModel: ObservableObject {
    @Published var title = ""
    @Published var note = ""
    @Published var link = ""
    @Published var place = "dump"
    @Published var ready = false
    // v1.69.0 picture mode
    @Published var isPicture = false
    @Published var reading = false
    @Published var picks: [Pick] = []
    @Published var readText = ""
    var close: (Bool) -> Void = { _ in }

    let accent: Color
    let shopOn: Bool
    let appName: String

    init() {
        appName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "the app"
        var hex = "#6548A8", shop = false
        if let s = UserDefaults(suiteName: appGroup)?.string(forKey: "widget"),
           let d = s.data(using: .utf8),
           let root = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            if let th = root["theme"] as? [String: Any], let a = th["accent"] as? String { hex = a }
            shop = (root["shop"] as? Bool) ?? false
        }
        accent = Color(hexString: hex)
        shopOn = shop
    }

    func fill(texts: [String], url: URL?) {
        var seen = Set<String>()
        var all = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .joined(separator: "\n")
        if let u = url {
            link = u.absoluteString
            all = all.replacingOccurrences(of: u.absoluteString, with: "")
        }
        let lines = all.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        title = String((lines.first ?? "").prefix(200))
        note = lines.dropFirst().joined(separator: "\n")
        if title.isEmpty, let u = url {
            let host = (u.host ?? "link").replacingOccurrences(of: "www.", with: "")
            title = "Look at \(host)"
        }
        ready = true
    }

    // v1.69.0: called with the words read from the picture (plus any text shared alongside it)
    func fillPicture(text: String) {
        readText = text
        picks = LetterReader.picks(from: text)
        reading = false
        ready = true
    }

    var addLabel: String {
        let n = picks.filter { $0.on && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        return n > 1 ? "Add \(n)" : "Add"
    }

    var canSave: Bool {
        if isPicture { return picks.contains { $0.on && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func save() {
        guard let d = UserDefaults(suiteName: appGroup) else { close(false); return }
        var adds = (d.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        let now = Date().timeIntervalSince1970
        if isPicture {
            let details = String(readText.prefix(3000))
            var i = 0.0
            for p in picks where p.on {
                let t = p.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { continue }
                var row: [String: Any] = ["t": t, "n": details, "u": "", "src": "share", "at": now + i * 0.001]
                if let day = p.date {
                    row["w"] = "letter"
                    row["d"] = LetterReader.dayString(day)
                    row["tm"] = p.hasTime ? LetterReader.timeString(day) : ""
                    if p.isEvent { row["ev"] = true }
                } else {
                    row["w"] = "dump"
                }
                adds.append(row)
                i += 1
            }
        } else {
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { close(false); return }
            adds.append(["t": t, "n": note, "u": link, "w": place, "src": "share", "at": now])
        }
        d.set(adds, forKey: "siriAdds")
        close(true)
    }
}

// v1.69.0 Turns the words read from a letter into suggested jobs.
enum LetterReader {
    static let maxPicks = 8

    // Read the words in a picture, top to bottom, on the phone.
    static func read(_ image: CGImage, done: @escaping (String) -> Void) {
        let req = VNRecognizeTextRequest { (r: VNRequest, _: Error?) in
            let obs = (r.results as? [VNRecognizedTextObservation]) ?? []
            let sorted = obs.sorted {
                let a = $0.boundingBox, b = $1.boundingBox
                if abs(a.midY - b.midY) > min(a.height, b.height) * 0.5 { return a.midY > b.midY } // Vision measures from the bottom
                return a.minX < b.minX
            }
            let lines = sorted.compactMap { $0.topCandidates(1).first?.string }
            done(joinLines(lines))
        }
        req.recognitionLevel = VNRequestTextRecognitionLevel.accurate
        req.usesLanguageCorrection = true
        DispatchQueue.global(qos: .userInitiated).async {
            do { try VNImageRequestHandler(cgImage: image, options: [:]).perform([req]) }
            catch { done("") }
        }
    }

    // Lines that carry on a sentence are joined with a space; a line after a full stop, colon,
    // or a short heading-like line starts a new paragraph.
    static func joinLines(_ lines: [String]) -> String {
        var out = ""
        for raw in lines {
            let l = raw.trimmingCharacters(in: .whitespaces)
            if l.isEmpty { continue }
            if out.isEmpty { out = l; continue }
            let prevLine = out.components(separatedBy: "\n").last ?? ""
            let endsSentence = prevLine.hasSuffix(".") || prevLine.hasSuffix("!") || prevLine.hasSuffix("?") || prevLine.hasSuffix(":")
            let startsLower = l.first.map { $0.isLowercase } ?? false
            let headingLike = prevLine.count < 30 && !startsLower
            out += (endsSentence || headingLike) && !startsLower ? "\n" + l : " " + l
        }
        return out
    }

    static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        for para in text.components(separatedBy: "\n") {
            para.enumerateSubstrings(in: para.startIndex..<para.endIndex, options: .bySentences) { s, _, _, _ in
                if let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { out.append(s) }
            }
        }
        return out
    }

    static func picks(from text: String) -> [Pick] {
        let all = sentences(text)
        var out: [Pick] = []
        var seen = Set<String>()
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)

        for s in all {
            if out.count >= maxPicks { break }
            let ns = s as NSString
            let found = detector?.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length)) ?? []
            // the first match that names a real day (not just a time) and isn't in the past
            var hit: NSTextCheckingResult? = nil
            for m in found {
                guard let d = m.date else { continue }
                let piece = ns.substring(with: m.range)
                if !namesDay(piece) { continue }
                if d < startOfToday { continue }
                hit = m; break
            }
            if let m = hit, let d = m.date {
                let piece = ns.substring(with: m.range)
                let t = tidy(cutOut(ns, m.range))
                if t.count < 3 { continue } // the line was only a date (e.g. the letter's own date)
                let timed = namesTime(piece)
                if looksLikeAnEvent(t, timed: timed) {
                    // v1.85.0: the event, plus a job for anything to send or bring for it
                    let (name, rest) = splitEvent(t)
                    if seen.insert("e:" + name.lowercased()).inserted {
                        out.append(Pick(on: true, title: name, date: d, hasTime: timed, isEvent: true))
                    }
                    if let job = jobFor(rest, event: name), seen.insert(job.lowercased()).inserted {
                        out.append(Pick(on: true, title: job, date: Calendar.current.startOfDay(for: d), hasTime: false))
                    }
                } else {
                    let job = returnJob(t)
                    if seen.insert(job.lowercased()).inserted {
                        out.append(Pick(on: true, title: job, date: d, hasTime: timed))
                    }
                }
            } else if found.isEmpty && looksLikeAJob(s) {
                let t = tidy(s)
                if t.count >= 3, seen.insert(t.lowercased()).inserted {
                    out.append(Pick(on: false, title: t, date: nil, hasTime: false))
                }
            }
        }
        // put dated ones first, soonest first, then the undated ones
        out.sort { a, b in
            switch (a.date, b.date) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            default: return false
            }
        }
        if out.isEmpty {
            // nothing with a day in it: offer one job to look at the letter, with the words in its details
            let first = all.first.map { tidy($0) } ?? ""
            out.append(Pick(on: true, title: first.isEmpty ? "Look at the letter" : first, date: nil, hasTime: false))
        }
        return out
    }

    // Takes the date words out of a sentence, with the little words just before them
    // ("on", "by", "is this"…), so "bring a packed lunch on Friday 12th December" becomes "bring a packed lunch".
    static func cutOut(_ ns: NSString, _ r: NSRange) -> String {
        var pre = " " + ns.substring(to: r.location)
        let suf = ns.substring(from: r.location + r.length)
        pre = pre.replacingOccurrences(of: "(?:\\s+(?:on|by|at|from|this|next|until|before|the|is|are|of|for))+\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        return pre.trimmingCharacters(in: .whitespaces) + " " + suf
    }

    static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static let timePattern = "\\b\\d{1,2}:\\d{2}\\s*(am|pm)?\\b|\\b\\d{1,2}(\\.\\d{2})?\\s*(am|pm)\\b|\\bnoon\\b|\\bmidday\\b"

    static func namesTime(_ piece: String) -> Bool { matches(piece, timePattern) }

    // true if the matched words name a day, not only a time ("at 3pm" alone isn't a day)
    static func namesDay(_ piece: String) -> Bool {
        let noTime = piece.replacingOccurrences(of: timePattern, with: " ", options: [.regularExpression, .caseInsensitive])
        return matches(noTime, "\\d|\\b(mon|tue|wed|thu|fri|sat|sun)[a-z]*\\b|\\b(jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\\b|\\bmay\\b|\\btoday\\b|\\btomorrow\\b|\\btonight\\b")
    }

    // v1.85.0 Is it something that happens (an event for the calendar) or something to do (a job)?
    // Things to do win: "Return the trip form" is a job even though it mentions a trip.
    static func looksLikeAnEvent(_ t: String, timed: Bool) -> Bool {
        if matches(t, "^(bring|send|return|pay|sign|book|complete|fill|buy|email|reply|call|ring|text|pack|label|order|hand in|register|apply|collect|check|make|get|pick)\\b(?!-?\\s?up)") { return false }
        if matches(t, "\\b(forms?|slips?|money|payment|consent|deadline|due)\\b") { return false }
        if matches(t, "\\b(day|party|parties|trip|outing|assembly|concert|show|performance|play|evening|morning|afternoon|appointment|pick-?\\s?up|drop-?\\s?off|closed|closure|inset|training|meeting|class|lesson|match|fair|fete|disco|festival|celebration|visit|session|holidays?|half[- ]term|term|wedding|birthday|club|swimming|sports|bake sale|graduation|picnic|playdate|coffee|lunch|dinner|gym|football|ballet|dance|rehearsal|check-?\\s?up|coming|arriving|visiting)\\b") { return true }
        return timed // a time on its own usually means somewhere to be
    }

    // "Pyjama day, £1 donation please" -> ("Pyjama day", "£1 donation please"); "We have sports day" -> "Sports day"
    static func splitEvent(_ t: String) -> (String, String) {
        var name = t, rest = ""
        if let r = t.range(of: "\\s*(,|;|\\s[-–—]\\s)\\s*", options: .regularExpression) {
            let first = String(t[..<r.lowerBound]), after = String(t[r.upperBound...])
            if first.count >= 3 { name = first; rest = after }
        }
        name = name.replacingOccurrences(of: "^(we (have|are having|will have|are holding|will be having)|there (is|will be)|it'?s|it is)\\s+(an?\\s+|the\\s+|our\\s+)?", with: "", options: [.regularExpression, .caseInsensitive])
        name = name.replacingOccurrences(of: "\\s+will be closed$", with: " closed", options: [.regularExpression, .caseInsensitive])
        name = name.trimmingCharacters(in: .whitespaces)
        if name.count < 3 { name = t; rest = "" }
        if let f = name.first { name = f.uppercased() + name.dropFirst() }
        return (name, rest)
    }

    // A job that goes with an event: money to send, or something to bring
    static func jobFor(_ rest: String, event: String) -> String? {
        if rest.isEmpty { return nil }
        let words = event.split(separator: " ")
        var ev = event
        if let w = words.first, !w.contains("'"), !w.contains("’"), w.count > 1, w.dropFirst().first.map({ $0.isLowercase }) ?? false {
            ev = ev.prefix(1).lowercased() + ev.dropFirst()
        }
        if let r = rest.range(of: "£\\s?\\d+(\\.\\d{2})?|\\b\\d+p\\b", options: .regularExpression) {
            let money = rest[r].replacingOccurrences(of: " ", with: "")
            return "Send \(money) for \(ev)"
        }
        if let r = rest.range(of: "\\b(bring|send in)\\s+.+$", options: [.regularExpression, .caseInsensitive]) {
            return tidy(String(rest[r]))
        }
        return nil
    }

    // "Trip forms back" -> "Return trip forms"
    static func returnJob(_ t: String) -> String {
        guard matches(t, "\\b(forms?|slips?|books?|letters?)\\s+back$") else { return t }
        var core = t.replacingOccurrences(of: "\\s+back$", with: "", options: [.regularExpression, .caseInsensitive])
        if let f = core.first, core.dropFirst().first.map({ $0.isLowercase }) ?? false { core = f.lowercased() + core.dropFirst() }
        return "Return " + core
    }

    static func looksLikeAJob(_ s: String) -> Bool {
        matches(s, "^(please|remember|don.?t forget|do not forget|kindly|could you|can you|we ask|reminder)\\b|\\b(bring|return|send in|sign|pay|book|wear|deadline|due)\\b")
    }

    // Shortens a sentence into a job name: drops polite lead-ins and leftover "on/by/at", trims, caps at 80 characters.
    static func tidy(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let leadIns = ["^just a (quick |friendly )?reminder( that)?,?\\s*", "^reminder:?\\s*", "^please (could|can) (you|parents|all children)?\\s*",
                       "^(could|can) (you|parents) (please )?", "^we would be grateful if (you|parents) could\\s*", "^parents are (reminded|asked) to\\s*",
                       "^please\\s*", "^kindly\\s*", "^don.?t forget (to )?", "^do not forget (to )?", "^remember (to )?"]
        for p in leadIns { t = t.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive]) }
        t = t.replacingOccurrences(of: "\\b(on|by|at|from|this|next|until|before)\\s*([,.;:!?)]|$)", with: "$2", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: "\\s+([,.;:!?])", with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-–—()").union(.whitespacesAndNewlines))
        t = t.replacingOccurrences(of: "\\s+(on|by|at|from|this|next|until|before)$", with: "", options: [.regularExpression, .caseInsensitive])
        if t.count > 80 {
            let cut = String(t.prefix(80))
            t = (cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? cut) + "…"
        }
        if let f = t.first { t = f.uppercased() + t.dropFirst() }
        return t
    }

    static func dayString(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func timeString(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    // Shrinks big photos before reading (share extensions have little memory to spare).
    static func cgImage(from data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2400]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    static func cgImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2400]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }
}

struct ShareView: View {
    @ObservedObject var model: ShareModel

    var body: some View {
        NavigationView {
            Group {
                if model.isPicture { pictureForm } else { textForm }
            }
            .navigationTitle(model.appName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.close(false) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(model.isPicture ? model.addLabel : "Save") { model.save() }.font(.body.weight(.semibold)).disabled(!model.canSave)
                }
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(model.accent)
    }

    var textForm: some View {
        Form {
            Section {
                if #available(iOS 16.0, *) {
                    TextField("What's the job?", text: $model.title, axis: .vertical).lineLimit(1...4)
                } else {
                    TextField("What's the job?", text: $model.title)
                }
                if !model.note.isEmpty {
                    Text(model.note).font(.footnote).foregroundColor(.secondary).lineLimit(4)
                }
                if !model.link.isEmpty {
                    Label(model.link, systemImage: "link").font(.footnote).foregroundColor(.secondary).lineLimit(1)
                }
            } footer: {
                Text("Add a day or time if you like, e.g. “Dentist for Adam Fri 3pm”.")
            }
            Section {
                Picker("Add to", selection: $model.place) {
                    Text("Brain dump").tag("dump")
                    Text("Today").tag("today")
                    Text("Tomorrow").tag("tomorrow")
                    if model.shopOn { Text("Shopping").tag("shop") }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Add to")
            } footer: {
                Text("It’ll be there next time you open \(model.appName).")
            }
        }
    }

    // v1.69.0 the tick list of jobs found in a screenshot or photo
    var pictureForm: some View {
        Form {
            if model.reading {
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Reading the picture…").foregroundColor(.secondary)
                    }
                }
            } else {
                if model.picks.contains(where: { $0.isEvent }) {
                    Section {
                        ForEach($model.picks) { $p in
                            if p.isEvent { pickRow($p) }
                        }
                    } header: {
                        Text("Events")
                    }
                }
                Section {
                    ForEach($model.picks) { $p in
                        if !p.isEvent { pickRow($p) }
                    }
                } header: {
                    Text("Jobs")
                } footer: {
                    Text("Untick any you don’t need. Events go on the calendar. Jobs with a day go on that day; the rest go to Brain dump. The words from the picture are saved in each one’s details.")
                }
                if !model.readText.isEmpty {
                    Section {
                        Text(model.readText).font(.footnote).foregroundColor(.secondary).lineLimit(8)
                    } header: {
                        Text("What it read")
                    }
                } else {
                    Section {
                        Text("Couldn’t find any words in this picture. You can still type a job above.")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    // v1.85.0 one found job or event: tick, name, day (and time), and a switch between job and event
    func pickRow(_ p: Binding<Pick>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                p.wrappedValue.on.toggle()
            } label: {
                Image(systemName: p.wrappedValue.on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(p.wrappedValue.on ? model.accent : Color(.tertiaryLabel))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(p.wrappedValue.on ? "Will be added" : "Won't be added")
            VStack(alignment: .leading, spacing: 6) {
                if #available(iOS 16.0, *) {
                    TextField(p.wrappedValue.isEvent ? "Event" : "Job", text: p.title, axis: .vertical).lineLimit(1...3)
                } else {
                    TextField(p.wrappedValue.isEvent ? "Event" : "Job", text: p.title)
                }
                if p.wrappedValue.date != nil {
                    DatePicker("Day",
                               selection: Binding(get: { p.wrappedValue.date ?? Date() }, set: { p.wrappedValue.date = $0 }),
                               displayedComponents: p.wrappedValue.hasTime ? [.date, .hourAndMinute] : [.date])
                        .labelsHidden()
                        .datePickerStyle(.compact)
                    Button(p.wrappedValue.isEvent ? "Make it a job" : "Make it an event") {
                        p.wrappedValue.isEvent.toggle()
                    }
                    .buttonStyle(.borderless)
                    .font(.footnote)
                    .foregroundColor(model.accent)
                } else {
                    Text("Brain dump").font(.footnote).foregroundColor(.secondary)
                }
            }
            .opacity(p.wrappedValue.on ? 1 : 0.5)
        }
        .padding(.vertical, 2)
    }
}

final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        model.close = { [weak self] saved in
            guard let ctx = self?.extensionContext else { return }
            if saved { ctx.completeRequest(returningItems: nil, completionHandler: nil) }
            else { ctx.cancelRequest(withError: NSError(domain: "MumBrainShare", code: NSUserCancelledError)) }
        }
        let host = UIHostingController(rootView: ShareView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        load()
    }

    private func load() {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var texts: [String] = []
        var url: URL? = nil
        var image: CGImage? = nil
        let wait = DispatchGroup()
        let hasImage = items.contains { ($0.attachments ?? []).contains { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) } }
        if hasImage {
            model.isPicture = true
            model.reading = true
        }
        for item in items {
            if let t = item.attributedContentText?.string, !t.isEmpty { texts.append(t) }
            for p in item.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    wait.enter()
                    p.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { v, _ in
                        var cg: CGImage? = nil
                        if let u = v as? URL { cg = LetterReader.cgImage(from: u) }
                        else if let d = v as? Data { cg = LetterReader.cgImage(from: d) }
                        else if let ui = v as? UIImage {
                            if let d = ui.jpegData(compressionQuality: 0.9) { cg = LetterReader.cgImage(from: d) }
                        }
                        DispatchQueue.main.async {
                            if image == nil { image = cg }
                            wait.leave()
                        }
                    }
                } else if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    wait.enter()
                    p.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { v, _ in
                        let u = (v as? URL) ?? ((v as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) })
                        DispatchQueue.main.async {
                            if url == nil, let u = u, !u.isFileURL { url = u }
                            wait.leave()
                        }
                    }
                } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    wait.enter()
                    p.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { v, _ in
                        let s = (v as? String) ?? ((v as? Data).flatMap { String(data: $0, encoding: .utf8) })
                        DispatchQueue.main.async {
                            if let s = s, !s.isEmpty { texts.append(s) }
                            wait.leave()
                        }
                    }
                }
            }
        }
        wait.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            if hasImage {
                let extra = texts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n")
                guard let img = image else { self.model.fillPicture(text: extra); return }
                LetterReader.read(img) { words in
                    let all = [extra, words].filter { !$0.isEmpty }.joined(separator: "\n")
                    DispatchQueue.main.async { self.model.fillPicture(text: all) }
                }
            } else {
                self.model.fill(texts: texts, url: url)
            }
        }
    }
}

extension Color {
    init(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt32(s, radix: 16) ?? 0x6548A8
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
