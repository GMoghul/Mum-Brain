// Home screen and lock screen widget: today's jobs at a glance, in the app's own colours and fonts.
// The app writes a small summary (next 8 days of jobs, brain dump count, theme) to the shared App Group;
// this widget only reads it. It moves to the next day by itself at midnight.

import WidgetKit
import SwiftUI
import UIKit
import AppIntents

// MARK: - Data from the app

struct WJob: Codable, Hashable, Identifiable {
    let id: String
    let t: String
    let tm: String
    let c: String
    let done: Bool
    let star: Bool
    var ev: Bool? = nil   // v1.34.0: an event (a colour bar, nothing to tick off, not counted as a job)
    var isEv: Bool { ev == true }
}

struct WDay: Codable {
    let d: String
    let jobs: [WJob]
    var n: Int? = nil    // all jobs that day (the app sends at most 14 of them)
    var nd: Int? = nil   // how many of those are done
}

struct WTheme: Codable {
    let accent: String
    let bg: String
    let ink: String
    let muted: String
    let line: String
    let w: [String]
    let wash: Double
    let mode: String
    var font: String? = nil   // the app's font choice (v1.10.0); "clean" = Soft serif
}

// v1.35.0 Week widget: one day of this week or next, as short pills
struct WPill: Codable {
    let t: String
    let c: String
    var k: Int? = nil    // events: 0 one day, 1 first, 2 middle, 3 last day of a multi-day event
    var x: Bool? = nil   // jobs: done
}

struct WWeekDay: Codable {
    let d: String
    let e: [WPill]
    let j: [WPill]
    var n: Int? = nil    // events + jobs still to do that day (more may exist than were sent)
}

// v1.41.2: a week's events laid out like the app's Events calendar: each event once, columns s...e (0 = Mon), row r
struct WBar: Codable {
    let t: String
    let c: String
    let s: Int
    let e: Int
    let r: Int
}

struct WWeekLayout: Codable {
    let w: String       // the Monday, yyyy-MM-dd
    let b: [WBar]
}

struct WData: Codable {
    let v: Int
    let days: [WDay]
    let marks: [String: Int]
    let dump: Int
    let late: Int
    let theme: WTheme
    var wk: [WWeekDay]? = nil
    var wl: [WWeekLayout]? = nil
}

enum Store {
    static let group = "group.com.gmoghul.mumbrainsorted"

    static func load() -> WData? {
        guard let s = UserDefaults(suiteName: group)?.string(forKey: "widget"),
              let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WData.self, from: d)
    }

    static let defaultTheme = WTheme(accent: "#6548A8", bg: "#FAF7F2", ink: "#23201C", muted: "#6B645B",
                                     line: "#ECE5DA", w: ["#D9CDF4", "#F4D7C7", "#CFE2D3"], wash: 0.5, mode: "auto")

    // Shown in the widget gallery before the app has sent anything
    static func sample() -> WData {
        let k = Fmt.ymd.string(from: Date())
        let jobs = [
            WJob(id: "1", t: "Dentist for Adam", tm: "3 pm", c: "#5B9FE0", done: false, star: true),
            WJob(id: "2", t: "Book car MOT", tm: "", c: "#62B07D", done: false, star: false),
            WJob(id: "3", t: "Toy rotation", tm: "", c: "#F29A4A", done: false, star: false),
            WJob(id: "4", t: "Organise soft play", tm: "", c: "#9483DB", done: true, star: false)
        ]
        return WData(v: 1, days: [WDay(d: k, jobs: jobs)], marks: [k: 3], dump: 4, late: 0, theme: defaultTheme)
    }
}

extension Store {
    // Tick or untick a job from the widget (iOS 17+). The widget's own copy updates straight away;
    // the app picks the tick up from "widgetTicks" the next time it opens and saves it properly.
    static func toggle(id: String, day: String) {
        guard let d = UserDefaults(suiteName: group) else { return }
        var nowDone = true
        if let s = d.string(forKey: "widget"), let data = s.data(using: .utf8),
           var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           var days = root["days"] as? [[String: Any]],
           let di = days.firstIndex(where: { ($0["d"] as? String) == day }),
           var jobs = days[di]["jobs"] as? [[String: Any]],
           let ji = jobs.firstIndex(where: { ($0["id"] as? String) == id }) {
            let was = (jobs[ji]["done"] as? Bool) ?? false
            nowDone = !was
            jobs[ji]["done"] = nowDone
            days[di]["jobs"] = jobs
            if let nd = days[di]["nd"] as? Int { days[di]["nd"] = max(0, nd + (nowDone ? 1 : -1)) }
            root["days"] = days
            if let out = try? JSONSerialization.data(withJSONObject: root), let str = String(data: out, encoding: .utf8) {
                d.set(str, forKey: "widget")
            }
        }
        var ticks = (d.array(forKey: "widgetTicks") as? [[String: Any]]) ?? []
        ticks.removeAll { ($0["id"] as? String) == id && ($0["d"] as? String) == day }
        ticks.append(["id": id, "d": day, "done": nowDone, "at": Date().timeIntervalSince1970])
        d.set(ticks, forKey: "widgetTicks")
    }
}

@available(iOSApplicationExtension 17.0, *)
struct ToggleJobIntent: AppIntent {
    static var title: LocalizedStringResource = "Tick off a job"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Job") var id: String
    @Parameter(title: "Day") var day: String
    init() {}
    init(id: String, day: String) {
        self.id = id
        self.day = day
    }
    func perform() async throws -> some IntentResult {
        Store.toggle(id: id, day: day)
        return .result()
    }
}

enum Fmt {
    static func make(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_GB")
        d.dateFormat = f
        return d
    }
    static let ymd: DateFormatter = {
        let d = DateFormatter()
        d.calendar = Calendar(identifier: .gregorian)
        d.locale = Locale(identifier: "en_US_POSIX")
        d.dateFormat = "yyyy-MM-dd"
        return d
    }()
    static let weekday = make("EEEE")
    static let dateLine = make("d MMMM")
    static let shortDate = make("d MMM")
    static let month = make("MMMM")
    static let shortMonth = make("MMM")
}

// MARK: - Colours and fonts (match the app)

func rgb(_ hex: String) -> (Double, Double, Double) {
    var s = hex.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") { s.removeFirst() }
    if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
    guard s.count == 6, let v = UInt32(s, radix: 16) else { return (0.6, 0.6, 0.6) }
    return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
}

extension Color {
    init(hex: String) {
        let c = rgb(hex)
        self.init(red: c.0, green: c.1, blue: c.2)
    }
}

func mixed(_ a: String, _ b: String, _ k: Double) -> Color {
    let x = rgb(a), y = rgb(b)
    return Color(red: x.0 * k + y.0 * (1 - k), green: x.1 * k + y.1 * (1 - k), blue: x.2 * k + y.2 * (1 - k))
}

// v1.15.2: the widget's tick, + button, progress bar and today circle use a deeper shade of the
// app icon's blue (#A9C6F2) in every theme, so white shows up clearly on it
let iconBlue = Color(hex: "#447DD4")
let iconBlueDark = Color(hex: "#598CD9")

struct Palette {
    let bg: Color
    let ink: Color
    let muted: Color
    let line: Color
    let accent: Color
    let w: [Color]
    let wash: Double
    var dark = false
}

func palette(_ t: WTheme, scheme: ColorScheme) -> Palette {
    let dark = t.mode == "dark" || (t.mode != "light" && scheme == .dark)
    if dark {
        return Palette(bg: Color(hex: "#131519"), ink: Color(hex: "#ECEEF1"), muted: Color(hex: "#8C929B"),
                       line: Color(hex: "#2B2F36"), accent: iconBlueDark,
                       w: t.w.map { Color(hex: $0) }, wash: 0, dark: true)
    }
    // v1.10.0: plain white background (no theme colour or wash), like Dawn
    return Palette(bg: Color.white,
                   ink: Color(hex: t.ink.isEmpty ? "#1B1E23" : t.ink),
                   muted: Color(hex: t.muted.isEmpty ? "#6E747D" : t.muted),
                   line: Color(hex: t.line.isEmpty ? "#E4E7EB" : t.line),
                   accent: iconBlue,
                   w: t.w.map { Color(hex: $0) }, wash: 0)
}

// Fonts follow the app's font choice (v1.11.0):
// The widget uses the standard iPhone font (SF Pro) whatever font is chosen in the app.
// The greeting is always a soft italic serif (Newsreader, or Fraunces for Soft).
enum F {
    static var font: String { Store.load()?.theme.font ?? "sfround" }
    static func sys(_ size: CGFloat, _ w: Font.Weight) -> Font {
        .system(size: size, weight: w) // standard iPhone font for every app font (rounded dropped in v1.22.3)
    }
    static func head(_ size: CGFloat) -> Font {
        switch font {
        case "clean": return .custom("Fraunces-SemiBold", size: size)
        case "news": return .custom("Newsreader-Regular", size: size * 1.06)
        default: return sys(size, .semibold)
        }
    }
    static func greet(_ size: CGFloat) -> Font {
        // v1.36.4: the greeting (and the Week widget's month) in Newsreader Italic at medium weight
        font == "clean" ? .custom("Fraunces-Italic", size: size) : .custom("Newsreader-MediumItalic", size: size * 1.08)
    }
    static func sub(_ size: CGFloat) -> Font { font == "clean" ? .custom("Fraunces-Italic", size: size) : sys(size, .regular) }
    static func body(_ size: CGFloat) -> Font { font == "clean" ? .custom("Figtree-Medium", size: size) : sys(size, .regular) }
    static func bold(_ size: CGFloat) -> Font { font == "clean" ? .custom("Figtree-SemiBold", size: size) : sys(size, .medium) }
}

// Progress bar drawn as the icon's three rows (lilac, blue, teal)
struct RowsBar: View {
    let frac: CGFloat
    let track: Color
    static let bands = [Color(hex: "#B8A3E8"), Color(hex: "#93B6EE"), Color(hex: "#9DD3CE")]
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 1.2) {
                ForEach(0..<3, id: \.self) { i in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1).fill(track)
                        RoundedRectangle(cornerRadius: 1).fill(RowsBar.bands[i]).frame(width: g.size.width * frac)
                    }
                }
            }
        }
    }
}

let starColor = Color(hex: "#F2C14E")
let todayURL = URL(string: "mumbrain://today")
let dumpURL = URL(string: "mumbrain://dump")!
let weekURL = URL(string: "mumbrain://week")

// MARK: - Timeline

enum WStyle { case wash, plain }

struct DayEntry: TimelineEntry {
    let date: Date
    let data: WData?

    var key: String { Fmt.ymd.string(from: date) }
    var day: WDay? { data?.days.first(where: { $0.d == key }) }
    var jobs: [WJob] { day?.jobs ?? [] }
    var events: [WJob] { jobs.filter { $0.isEv } }
    var tasks: [WJob] { jobs.filter { !$0.isEv } }
    // events first, then the jobs still to do
    var open: [WJob] { events + tasks.filter { !$0.done } }
    var total: Int { max(day?.n ?? 0, tasks.count) }
    var doneCount: Int { day?.nd ?? tasks.filter { $0.done }.count }
    var jobsLeft: Int { max(0, total - doneCount) }
    var openCount: Int { events.count + jobsLeft }
    var dump: Int { data?.dump ?? 0 }
    var late: Int { data?.late ?? 0 }
    var weekday: String { Fmt.weekday.string(from: date) }
    var dateLine: String { Fmt.dateLine.string(from: date) }
    var shortDate: String { Fmt.shortDate.string(from: date) }
    // British, the way you'd say it: "It's Sunday", "25th October", "25th Oct"
    var itsDay: String { "It\u{2019}s \(weekday)" }
    var ordinal: String {
        let n = Calendar.current.component(.day, from: date)
        let suf = (11...13).contains(n % 100) ? "th" : ([1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th")
        return "\(n)\(suf)"
    }
    var spokenDate: String { "\(ordinal) \(Fmt.month.string(from: date))" }
    var spokenShort: String { "\(ordinal) \(Fmt.shortMonth.string(from: date))" }
    var greeting: String {
        let h = Calendar.current.component(.hour, from: date)
        return h < 12 ? "Good morning" : (h < 17 ? "Good afternoon" : "Good evening")
    }
    var headline: String {
        if jobs.isEmpty { return "Nothing planned" }
        if open.isEmpty { return "All done today" }
        return jobsLeft == 1 ? "1 to do today" : "\(jobsLeft) to do today"
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry {
        DayEntry(date: Date(), data: Store.sample())
    }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(DayEntry(date: Date(), data: Store.load() ?? Store.sample()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let data = Store.load()
        let now = Date()
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        var dates: [Date] = [now]
        // a new entry each midnight (new day) and at noon / 5pm (greeting changes), for the next 8 days
        for day in 0..<8 {
            guard let d = cal.date(byAdding: .day, value: day, to: start) else { continue }
            for hour in [0, 12, 17] {
                if let t = cal.date(bySettingHour: hour, minute: 0, second: 0, of: d), t > now { dates.append(t) }
            }
        }
        completion(Timeline(entries: dates.map { DayEntry(date: $0, data: data) }, policy: .atEnd))
    }
}

// MARK: - Pieces

struct Wash: View {
    let p: Palette
    var body: some View {
        GeometryReader { g in
            ZStack {
                p.bg
                if p.wash > 0 && p.w.count >= 3 {
                    blob(p.w[0], UnitPoint(x: 0.15, y: 0.2), g.size, 0.6)
                    blob(p.w[1], UnitPoint(x: 0.9, y: 0.15), g.size, 0.5)
                    blob(p.w[2], UnitPoint(x: 0.75, y: 0.95), g.size, 0.6)
                }
            }
        }
    }

    func blob(_ c: Color, _ at: UnitPoint, _ size: CGSize, _ r: CGFloat) -> some View {
        RadialGradient(gradient: Gradient(colors: [c.opacity(p.wash), c.opacity(0)]), center: at,
                       startRadius: 0, endRadius: max(size.width, size.height) * r)
    }
}

// The app icon (brain in rows), shown top left
struct BrainIcon: View {
    let size: CGFloat
    var body: some View {
        Group {
            if let ui = UIImage(named: "BrainIcon") {
                Image(uiImage: ui).resizable().interpolation(.high)
            } else {
                RowsBar(frac: 1, track: .clear)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).stroke(Color.black.opacity(0.06), lineWidth: 0.5))
    }
}

// v1.35.14: the brain mark on its own (no tile), for sitting beside text like a logo
struct BrainMark: View {
    let size: CGFloat
    var body: some View {
        Group {
            if let ui = UIImage(named: "BrainMark") {
                Image(uiImage: ui).resizable().interpolation(.high).scaledToFit()
            } else {
                BrainIcon(size: size)
            }
        }
        .frame(width: size, height: size)
    }
}

// One soft, slightly wavy brushstroke row
struct BrushRow: Shape {
    let seed: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height, steps = 24
        func wob(_ x: Double, _ k: Double) -> CGFloat { CGFloat(sin(x * 0.045 + seed * k) * 0.6 + sin(x * 0.13 + seed * 2.1 * k) * 0.35) }
        p.move(to: CGPoint(x: -4, y: r.minY + wob(0, 1)))
        for i in 1...steps { let x = Double(w + 8) * Double(i) / Double(steps) - 4; p.addLine(to: CGPoint(x: CGFloat(x), y: r.minY + wob(x, 1))) }
        for i in stride(from: steps, through: 0, by: -1) { let x = Double(w + 8) * Double(i) / Double(steps) - 4; p.addLine(to: CGPoint(x: CGFloat(x), y: r.minY + h + wob(x, 1.7))) }
        p.closeSubpath()
        return p
    }
}

// Purple/blue + in the bottom right: opens Brain dump, ready to add
struct AddButton: View {
    let p: Palette
    var body: some View {
        Link(destination: dumpURL) {
            ZStack {
                Circle().fill(p.accent)
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 26, height: 26)
        }
        .accessibilityLabel("Add to Brain dump")
    }
}

// The three painted rows, filling whatever height they're given (sits behind the bottom line, edge to edge)
struct WashBand: View {
    let dark: Bool
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { i in
                BrushRow(seed: Double(i) * 1.9 + 0.7).fill(RowsBar.bands[i])
            }
        }
        .blur(radius: 0.7)
        .opacity(dark ? 0.35 : 0.55)
        .allowsHitTesting(false)
    }
}

// The bottom line: job count on the left, "+N more", and the + button, with the wash centred behind it
struct BottomLine<Left: View, Mid: View>: View {
    let p: Palette
    let style: WStyle
    let leftWidth: CGFloat
    @ViewBuilder let left: () -> Left
    @ViewBuilder let mid: () -> Mid
    var body: some View {
        HStack(spacing: 14) {
            if leftWidth > 0 {
                left().frame(width: leftWidth, alignment: .leading)
            }
            mid()
            Spacer(minLength: 4)
            AddButton(p: p)
        }
        .frame(height: 26)
        .background(
            Group {
                if style == .wash {
                    WashBand(dark: p.dark).frame(height: 20).padding(.horizontal, -24)
                }
            }
        )
    }
}

struct Tick: View {
    let color: Color
    let done: Bool
    let size: CGFloat
    var check: Color = .white
    var body: some View {
        ZStack {
            if done {
                Circle().fill(color)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.55, weight: .bold))
                    .foregroundColor(check)
            } else {
                Circle().strokeBorder(color, lineWidth: max(1.5, size * 0.13))
            }
        }
        .frame(width: size, height: size)
    }
}

struct Row: View {
    let job: WJob
    let p: Palette
    let size: CGFloat
    var day: String = ""
    var tick: some View { Tick(color: p.ink, done: job.done, size: size + 1, check: p.bg) }
    var body: some View {
        HStack(spacing: 7) {
            if job.isEv {
                // an event: a filled dot in its colour, a little smaller than the tick ring (v1.35.0)
                // v1.70.0: a pale wash with a fine ring in the event colour, like the app's event icons
                Circle()
                    .fill(Color(hex: job.c).opacity(p.dark ? 0.55 : 0.42))
                    .overlay(Circle().strokeBorder(Color(hex: job.c).opacity(0.9), lineWidth: 1.25))
                    .frame(width: size + 1, height: size + 1)
            } else if #available(iOSApplicationExtension 17.0, *), !day.isEmpty {
                // tap the circle to tick the job off (bigger tap area than the circle itself)
                Button(intent: ToggleJobIntent(id: job.id, day: day)) {
                    tick.padding(6).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-6)
            } else {
                tick
            }
            Text(job.t)
                .font(F.body(size))
                .foregroundColor(job.done ? p.muted : p.ink)
                .strikethrough(job.done, color: p.muted)
                .lineLimit(1)
            Spacer(minLength: 2)
            if !job.tm.isEmpty {
                Text(job.tm)
                    .font(F.body(size - 2))
                    .foregroundColor(p.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}

struct JobList: View {
    let e: DayEntry
    let p: Palette
    let limit: Int
    let size: CGFloat
    let spacing: CGFloat
    var jobsOnly = false   // Week widget: its events are already on the calendar above (v1.35.4)
    var body: some View {
        // ticked-off jobs drop off the widget (the app keeps the record), so the next jobs move up.
        // show every job still to do if they all fit, otherwise leave a line for "+N more"
        let items = jobsOnly ? e.tasks.filter { !$0.done } : e.open
        let count = jobsOnly ? e.jobsLeft : e.openCount
        let shown = count <= limit ? items : Array(items.prefix(max(0, limit - 1)))
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(shown) { j in
                Row(job: j, p: p, size: size, day: e.key)
            }
            if count > shown.count {
                Text("+\(count - shown.count) more")
                    .font(F.body(size - 1.5))
                    .foregroundColor(p.muted)
            }
        }
    }
}

// Medium widget list: up to `count` jobs, centred in the space above the bottom line
struct MediumJobs: View {
    let e: DayEntry
    let p: Palette
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(e.open.prefix(count))) { j in
                Row(job: j, p: p, size: 12, day: e.key)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct Message: View {
    let e: DayEntry
    let p: Palette
    let size: CGFloat
    var centred = false
    var sub: String {
        if e.tasks.isEmpty { return e.dump > 0 ? "\(e.dump) waiting in Brain dump" : "Enjoy your day" }
        return e.doneCount == 1 ? "1 job ticked off" : "\(e.doneCount) jobs ticked off"
    }
    var body: some View {
        if centred {
            // all done / nothing planned: a calm resting state in the middle of the space
            VStack(spacing: 5) {
                if !e.tasks.isEmpty {
                    Tick(color: p.accent, done: true, size: size + 8).padding(.bottom, 2)
                }
                Text(e.headline).font(F.bold(size)).foregroundColor(p.ink)
                Text(sub).font(F.body(size - 1.5)).foregroundColor(p.muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if !e.tasks.isEmpty {
                        Tick(color: p.accent, done: true, size: size + 2)
                    }
                    Text(e.headline).font(F.bold(size)).foregroundColor(p.ink)
                }
                Text(sub).font(F.body(size - 1.5)).foregroundColor(p.muted)
            }
        }
    }
}

struct ProgressLine: View {
    let e: DayEntry
    let p: Palette
    var body: some View {
        let total = e.total
        let frac = total > 0 ? CGFloat(e.doneCount) / CGFloat(total) : 0
        if e.doneCount == 0 {
            // nothing ticked yet: no empty bar or zero, just the count
            Text(total == 1 ? "1 job today" : "\(total) jobs today")
                .font(F.body(11))
                .foregroundColor(p.muted)
        } else {
        VStack(alignment: .leading, spacing: 4) {
            RowsBar(frac: frac, track: p.line)
                .frame(height: 7)
            Text("\(e.doneCount) of \(total) done")
                .font(F.body(11))
                .foregroundColor(p.muted)
        }
        }
    }
}

struct MiniMonth: View {
    let e: DayEntry
    let p: Palette
    let cell: CGFloat = 13

    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }
    var first: Date {
        cal.date(from: cal.dateComponents([.year, .month], from: e.date)) ?? e.date
    }
    var daysInMonth: Int { cal.range(of: .day, in: .month, for: first)?.count ?? 30 }
    var offset: Int { (cal.component(.weekday, from: first) + 5) % 7 }
    var todayN: Int { cal.component(.day, from: e.date) }
    var rows: Int { (offset + daysInMonth + 6) / 7 }

    func marked(_ n: Int) -> Bool {
        guard let d = cal.date(byAdding: .day, value: n - 1, to: first) else { return false }
        return (e.data?.marks[Fmt.ymd.string(from: d)] ?? 0) > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Fmt.month.string(from: e.date).uppercased())
                .font(F.bold(8.5))
                .tracking(1)
                .foregroundColor(p.muted)
                .padding(.bottom, 1)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i])
                        .font(F.bold(7.5))
                        .foregroundColor(p.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        dayCell(r * 7 + c - offset + 1)
                    }
                }
            }
        }
    }

    func dayCell(_ n: Int) -> some View {
        ZStack {
            if n >= 1 && n <= daysInMonth {
                if n == todayN {
                    Circle().fill(p.accent).frame(width: cell + 1, height: cell + 1)
                }
                Text("\(n)")
                    .font(F.body(8))
                    .foregroundColor(n == todayN ? Color.white : (n < todayN ? p.muted : p.ink))
                if n != todayN && marked(n) {
                    Circle().fill(p.accent).frame(width: 2.5, height: 2.5).offset(y: cell * 0.48)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: cell)
    }
}

struct BrainDumpChip: View {
    let e: DayEntry
    let p: Palette
    var body: some View {
        Link(destination: dumpURL) {
            HStack(spacing: 5) {
                Image(systemName: "tray").font(.system(size: 10.5, weight: .semibold))
                Text(e.dump == 1 ? "1 in Brain dump" : "\(e.dump) in Brain dump").font(F.bold(11.5))
            }
            .foregroundColor(p.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(p.accent.opacity(0.13)))
        }
    }
}

// MARK: - Sizes

// v1.35.7: the small widget is a calm daily nudge rather than a squeezed list:
// the icon, the day and date, and the same wash and + as the medium one, with the job count on the wash
struct SmallView: View {
    let e: DayEntry
    let p: Palette
    var count: String {
        if e.total == 0 { return "No jobs today" }
        if e.jobsLeft == 0 { return "All done" }
        if e.doneCount > 0 { return "\(e.doneCount) of \(e.total) done" }
        return e.total == 1 ? "1 job today" : "\(e.total) jobs today"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrainIcon(size: 30)
            Spacer(minLength: 6)
            Text(e.weekday)
                .font(F.sub(17))
                .foregroundColor(p.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(e.spokenDate)
                .font(F.sub(13))
                .foregroundColor(p.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 1)
            Spacer(minLength: 6)
            BottomLine(p: p, style: .wash, leftWidth: 86) {
                Text(count)
                    .font(F.body(11))
                    .foregroundColor(p.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } mid: {
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct MediumView: View {
    let e: DayEntry
    let p: Palette
    let style: WStyle
    var body: some View {
        // up to 5 jobs, fewer if the iPhone's text size is larger (so nothing gets cut off)
        if #available(iOS 16.0, *) {
            ViewThatFits(in: .vertical) {
                MediumBody(e: e, p: p, style: style, count: 5)
                MediumBody(e: e, p: p, style: style, count: 4)
                MediumBody(e: e, p: p, style: style, count: 3)
            }
        } else {
            MediumBody(e: e, p: p, style: style, count: 5)
        }
    }
}

struct MediumBody: View {
    let e: DayEntry
    let p: Palette
    let style: WStyle
    let count: Int
    var resting: Bool { e.open.isEmpty }   // all done, or nothing planned
    var more: Int { max(0, e.openCount - min(count, e.open.count)) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    BrainIcon(size: 34).padding(.bottom, 7)
                    Text(e.greeting + "!")
                        .font(F.greet(17))
                        .foregroundColor(p.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(e.weekday)
                        .font(F.sub(13.5))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                        .padding(.top, 3)
                    Text(e.spokenDate)
                        .font(F.sub(13.5))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(width: 122, alignment: .topLeading)

                Group {
                    if resting {
                        Message(e: e, p: p, size: 14, centred: true)
                    } else {
                        MediumJobs(e: e, p: p, count: count)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity, alignment: .top)

            BottomLine(p: p, style: style, leftWidth: 122) {
                if !resting {
                    if style == .wash || e.doneCount == 0 {
                        // on the wash the rows are already there, so just the words
                        Text(e.doneCount == 0 ? (e.total == 1 ? "1 job today" : "\(e.total) jobs today") : "\(e.doneCount) of \(e.total) done")
                            .font(F.body(11.5))
                            .foregroundColor(p.muted)
                            .lineLimit(1)
                    } else {
                        ProgressLine(e: e, p: p)
                    }
                }
            } mid: {
                if !resting && more > 0 {
                    Text("+\(more) more")
                        .font(F.body(11.5))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
            }
            .padding(.top, 6)
        }
    }
}

struct LargeView: View {
    let e: DayEntry
    let p: Palette
    let style: WStyle
    var body: some View {
        // up to 7 jobs when they sit comfortably, otherwise 6 (or 5 with a larger iPhone text size)
        Group {
            if #available(iOS 16.0, *), !e.open.isEmpty {
                ViewThatFits(in: .vertical) {
                    LargeBody(e: e, p: p, style: style, limit: 7)
                    LargeBody(e: e, p: p, style: style, limit: 6)
                    LargeBody(e: e, p: p, style: style, limit: 5)
                }
            } else {
                LargeBody(e: e, p: p, style: style, limit: 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct LargeBody: View {
    let e: DayEntry
    let p: Palette
    let style: WStyle
    let limit: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    BrainIcon(size: 38).padding(.bottom, 8)
                    Text(e.greeting + "!")
                        .font(F.greet(21))
                        .foregroundColor(p.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(e.weekday)
                        .font(F.sub(15))
                        .foregroundColor(p.muted)
                        .padding(.top, 3)
                    Text(e.spokenDate)
                        .font(F.sub(15))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                MiniMonth(e: e, p: p).frame(width: 124)
            }
            if !e.open.isEmpty {
                ProgressLine(e: e, p: p).padding(.top, 8)
            }
            Group {
                if e.open.isEmpty {
                    Message(e: e, p: p, size: 15, centred: true)
                } else {
                    JobList(e: e, p: p, limit: limit, size: 14, spacing: 8)
                }
            }
            .padding(.top, 12)
            Spacer(minLength: 4)
            BottomLine(p: p, style: style, leftWidth: 0) {
                EmptyView()
            } mid: {
                HStack(spacing: 10) {
                    if e.dump > 0 {
                        BrainDumpChip(e: e, p: p)
                    }
                    if e.late > 0 {
                        Text("\(e.late) still to do from earlier")
                            .font(F.body(11))
                            .foregroundColor(p.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

struct NoData: View {
    let p: Palette
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today").font(F.head(20)).foregroundColor(p.ink)
            Text("Open the app once to see your jobs here.")
                .font(F.body(12))
                .foregroundColor(p.muted)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

@available(iOSApplicationExtension 16.0, *)
struct AccessoryView: View {
    let e: DayEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            if e.jobs.isEmpty {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold))
                }
            } else {
                Gauge(value: Double(e.doneCount), in: 0...Double(max(1, e.total))) {
                    Text("Done")
                } currentValueLabel: {
                    Text("\(e.jobsLeft)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
            }
        case .accessoryInline:
            Text(e.headline)
        default:
            VStack(alignment: .leading, spacing: 1) {
                Text(e.headline).font(.headline).widgetAccentable()
                ForEach(Array(e.open.prefix(2))) { j in
                    Text(j.tm.isEmpty ? j.t : "\(j.tm) · \(j.t)")
                        .font(.caption)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Widget

struct WidgetBg: ViewModifier {
    let p: Palette
    let accessory: Bool
    var wash = false
    var dark = false

    @ViewBuilder
    func bg() -> some View {
        ZStack {
            Wash(p: p)
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            if accessory {
                content.containerBackground(for: .widget) { Color.clear }
            } else {
                content.containerBackground(for: .widget) { bg() }
            }
        } else {
            if accessory {
                content
            } else {
                content.padding(16).background(bg())
            }
        }
    }
}

struct EntryView: View {
    let e: DayEntry
    var style: WStyle = .wash
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme

    var accessory: Bool {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge: return false
        default: return true
        }
    }

    var body: some View {
        let p = palette(e.data?.theme ?? Store.defaultTheme, scheme: scheme)
        let t = e.data?.theme ?? Store.defaultTheme
        let dark = t.mode == "dark" || (t.mode != "light" && scheme == .dark)
        content(p)
            .modifier(WidgetBg(p: p, accessory: accessory, dark: dark))
            .widgetURL(todayURL)
    }

    @ViewBuilder
    func content(_ p: Palette) -> some View {
        if e.data == nil {
            NoData(p: p)
        } else {
            switch family {
            case .systemSmall:
                SmallView(e: e, p: p)
            case .systemMedium:
                MediumView(e: e, p: p, style: style)
            case .systemLarge, .systemExtraLarge:
                LargeView(e: e, p: p, style: style)
            default:
                if #available(iOSApplicationExtension 16.0, *) {
                    AccessoryView(e: e)
                }
            }
        }
    }
}

struct TodayWidget: Widget {
    let kind = "MumBrainToday"

    var families: [WidgetFamily] {
        if #available(iOSApplicationExtension 16.0, *) {
            // v1.35.6: home screen keeps small and medium only (the large size is now the Week widget)
            return [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        }
        return [.systemSmall, .systemMedium]
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            EntryView(e: entry)
        }
        .configurationDisplayName("Today")
        .description("Today's jobs at a glance, with a soft painted wash. Tap to open Today.")
        .supportedFamilies(families)
    }
}

// The same widget without the painted wash (just the app icon), for a cleaner look
struct TodaySimpleWidget: Widget {
    let kind = "MumBrainTodaySimple"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            EntryView(e: entry, style: .plain)
        }
        .configurationDisplayName("Today · Simple")
        .description("Today's jobs at a glance, clean and white. Tap to open Today.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Week widget (v1.35.0): Mon – Sun like a wall calendar, events as filled pills, jobs as tinted pills

// dark text on light colours, white on darker ones, so every pill stays readable
func lightHex(_ hex: String) -> Bool {
    var h = hex.trimmingCharacters(in: .whitespaces)
    if h.hasPrefix("#") { h.removeFirst() }
    guard h.count == 6, let v = UInt32(h, radix: 16) else { return false }
    let r = Double((v >> 16) & 255) / 255, g = Double((v >> 8) & 255) / 255, b = Double(v & 255) / 255
    return 0.299 * r + 0.587 * g + 0.114 * b > 0.68
}

struct WeekPill: View {
    let pill: WPill
    let ev: Bool
    let p: Palette
    var body: some View {
        let c = Color(hex: pill.c)
        let k = pill.k ?? 0
        // the pill takes its column's width; the name sits on top and is cut off at the edge (like TimeTree),
        // so a long name can never push the columns wider (v1.35.1)
        // v1.70.0: events match the app's Month calendar - a soft watercolour wash of the event colour,
        // a fine outline in that colour and deeper-tinted words, instead of a solid block
        let inkHex = p.dark ? "#ECEEF1" : "#23201C"
        RoundedRectangle(cornerRadius: 3.5)
            .fill(ev ? AnyShapeStyle(LinearGradient(colors: [c.opacity(p.dark ? 0.55 : 0.46), c.opacity(p.dark ? 0.40 : 0.32)],
                                                    startPoint: .leading, endPoint: .trailing))
                     : AnyShapeStyle(c.opacity(p.dark ? 0.32 : 0.16)))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .strokeBorder(ev ? c.opacity(0.85) : Color.clear, lineWidth: 0.75)
            )
            .frame(maxWidth: .infinity)
            .frame(height: 11.5)
            .overlay(
                Text(pill.t)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(ev ? mixed(pill.c, inkHex, 0.58) : p.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 2.5),
                alignment: .leading
            )
            .clipped()
            // a multi-day event runs on into the next day's column
            .padding(.leading, (k == 2 || k == 3) ? -1.5 : 0)
            .padding(.trailing, (k == 1 || k == 2) ? -1.5 : 0)
    }
}

struct WeekDayColumn: View {
    let day: WWeekDay?
    let date: Date
    let isToday: Bool
    let p: Palette
    let maxPills: Int
    var body: some View {
        // events only (v1.35.1): jobs stay on the Today widgets
        let ev = day?.e ?? []
        let all: [(WPill, Bool)] = ev.map { ($0, true) }
        let total = all.count
        // v1.35.16: always room for maxPills events; any more show as "+N" on a line underneath
        let shown = Array(all.prefix(maxPills))
        VStack(spacing: 2) {
            Text(Fmt.weekday.string(from: date).prefix(3).uppercased())
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(p.muted)
                .lineLimit(1)
            ZStack {
                if isToday { Circle().fill(p.accent) }
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isToday ? .white : p.ink)
            }
            .frame(width: 17, height: 17)
            .padding(.bottom, 1)
            ForEach(0..<shown.count, id: \.self) { i in
                WeekPill(pill: shown[i].0, ev: shown[i].1, p: p)
            }
            if total > shown.count {
                Text("+\(total - shown.count)")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(p.ink)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .top) // only as tall as its events (v1.35.3)
    }
}

// v1.41.2: the day names and dates across the top of the week
struct WeekDayHead: View {
    let date: Date
    let isToday: Bool
    let p: Palette
    var body: some View {
        VStack(spacing: 2) {
            Text(Fmt.weekday.string(from: date).prefix(3).uppercased())
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(p.muted)
                .lineLimit(1)
            ZStack {
                if isToday { Circle().fill(p.accent) }
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(isToday ? .white : p.ink)
            }
            .frame(width: 17, height: 17)
            .padding(.bottom, 1)
        }
        .frame(minWidth: 0, maxWidth: .infinity)
    }
}

// v1.41.2: one event as a bar, as wide as the days it covers
// v1.72.0: the bars the Week widget actually draws now get the Month calendar's look too (v1.70 only reached
// the older WeekPill) - a soft watercolour wash of the event colour, a fine outline and deeper-tinted words
struct WeekBar: View {
    let bar: WBar
    let p: Palette
    var body: some View {
        let c = Color(hex: bar.c)
        let inkHex = p.dark ? "#ECEEF1" : "#23201C"
        RoundedRectangle(cornerRadius: 3.5)
            .fill(LinearGradient(colors: [c.opacity(p.dark ? 0.55 : 0.46), c.opacity(p.dark ? 0.40 : 0.32), c.opacity(p.dark ? 0.48 : 0.40)],
                                 startPoint: .leading, endPoint: .trailing))
            .overlay(
                RoundedRectangle(cornerRadius: 3.5)
                    .strokeBorder(c.opacity(0.85), lineWidth: 0.75)
            )
            .overlay(
                Text(bar.t)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(mixed(bar.c, inkHex, 0.58))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.leading, 2.5),
                alignment: .leading
            )
            .clipped()
    }
}

// v1.41.2: the week with events as bars across their days (multi-day and Mon–Thu repeats as one bar), any more as "+N"
struct WeekLaneCalendar: View {
    let dates: [Date]
    let todayKey: String
    let lay: WWeekLayout
    let p: Palette
    let maxPills: Int
    let rowH: CGFloat = 11.5
    let gap: CGFloat = 2
    let sp: CGFloat = 3
    var shown: [WBar] { lay.b.filter { $0.r < maxPills } }
    var over: [Int] {
        (0..<7).map { c in lay.b.filter { $0.r >= maxPills && $0.s <= c && c <= $0.e }.count }
    }
    var rows: Int { min(maxPills, (lay.b.map { $0.r }.max() ?? -1) + 1) }
    var body: some View {
        let more = over
        let anyMore = more.contains { $0 > 0 }
        let h = CGFloat(rows) * (rowH + gap) + (anyMore ? 12 : 0)
        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: sp) {
                ForEach(0..<dates.count, id: \.self) { i in
                    WeekDayHead(date: dates[i], isToday: Fmt.ymd.string(from: dates[i]) == todayKey, p: p)
                }
            }
            .padding(.bottom, 2)
            GeometryReader { geo in
                let colW = (geo.size.width - sp * 6) / 7
                ZStack(alignment: .topLeading) {
                    ForEach(0..<shown.count, id: \.self) { i in
                        let b = shown[i]
                        WeekBar(bar: b, p: p)
                            .frame(width: CGFloat(b.e - b.s + 1) * colW + CGFloat(b.e - b.s) * sp, height: rowH)
                            .offset(x: CGFloat(b.s) * (colW + sp), y: CGFloat(b.r) * (rowH + gap))
                    }
                    ForEach(0..<7, id: \.self) { c in
                        if more[c] > 0 {
                            Text("+\(more[c])")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundColor(p.ink)
                                .frame(width: colW, alignment: .center)
                                .offset(x: CGFloat(c) * (colW + sp), y: CGFloat(rows) * (rowH + gap))
                        }
                    }
                }
                .frame(width: geo.size.width, height: h, alignment: .topLeading)
            }
            .frame(height: h)
        }
    }
}

struct WeekCalendar: View {
    let e: DayEntry
    let p: Palette
    let maxPills: Int
    var body: some View {
        var cal = Calendar.current
        cal.firstWeekday = 2   // weeks run Monday to Sunday
        let start = cal.dateInterval(of: .weekOfYear, for: e.date)?.start ?? cal.startOfDay(for: e.date)
        let dates = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        let todayKey = Fmt.ymd.string(from: e.date)
        // v1.41.2: newer app versions send the week ready laid out as bars
        if let lay = e.data?.wl?.first(where: { $0.w == Fmt.ymd.string(from: start) }) {
            return AnyView(WeekLaneCalendar(dates: dates, todayKey: todayKey, lay: lay, p: p, maxPills: maxPills))
        }
        return AnyView(HStack(alignment: .top, spacing: 3) {
            ForEach(0..<dates.count, id: \.self) { i in
                let key = Fmt.ymd.string(from: dates[i])
                WeekDayColumn(day: e.data?.wk?.first(where: { $0.d == key }), date: dates[i],
                              isToday: key == todayKey, p: p, maxPills: maxPills)
            }
        })
    }
}

// v1.35.2: the same bottom line as the Today widget (painted wash, + at its right end).
// Medium: the week's events. Large: the week's events, then today's events and jobs underneath.
struct WeekView: View {
    let e: DayEntry
    let p: Palette
    let large: Bool
    var body: some View {
        Group {
            // events come first: the calendar keeps its room and today's jobs shrink to fit, the rest as "+N more"
            if large, #available(iOS 16.0, *), e.jobsLeft > 0 {
                ViewThatFits(in: .vertical) {
                    WeekBody(e: e, p: p, large: true, limit: 6, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 5, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 4, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 3, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 2, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 1, pills: 6)
                    WeekBody(e: e, p: p, large: true, limit: 1, pills: 5)
                }
            } else {
                WeekBody(e: e, p: p, large: large, limit: 4, pills: large ? 7 : 3)
                    .padding(.top, large ? 0 : -4)   // medium: a little of the top margin, so 3 events and a "+N" fit
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct WeekBody: View {
    let e: DayEntry
    let p: Palette
    let large: Bool
    let limit: Int
    var pills = 3
    // events this week (Mon – Sun), a multi-day one counted once
    var weekEvents: Int {
        var cal = Calendar.current
        cal.firstWeekday = 2
        guard let week = cal.dateInterval(of: .weekOfYear, for: e.date) else { return 0 }
        // v1.41.2: each bar is one event (a Mon–Thu repeat counts once)
        if let lay = e.data?.wl?.first(where: { $0.w == Fmt.ymd.string(from: week.start) }) { return lay.b.count }
        var n = 0
        for d in e.data?.wk ?? [] {
            guard let day = Fmt.ymd.date(from: d.d), week.contains(day) else { continue }
            for pill in d.e where (pill.k ?? 0) < 2 { n += 1 }
        }
        return n
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // v1.35.16: the month centred in the Today widget's italic (a touch heavier), the brain mark
            // hanging to its left, and a thin line in the wash's blue above the days
            // v1.36.3: a true bold italic serif (the phone's own New York), sized to match the chosen mockup:
            // the month about 1.6x the dates, the brain a little taller than the word
            let mark: CGFloat = large ? 21 : 19
            Text(Fmt.month.string(from: e.date))
                .font(F.greet(large ? 19 : 17))   // v1.36.4: same font, weight and size as the Today widget's greeting
                .foregroundColor(p.ink)
                .lineLimit(1)
                .overlay(BrainMark(size: mark).offset(x: -(mark + 6)), alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: large ? 23 : 20)
            Rectangle()
                .fill(Color(hex: "#A9C6F2").opacity(0.6))
                .frame(height: 1)
                .padding(.horizontal, 2)
                .padding(.top, 3)
                .padding(.bottom, 3)
            WeekCalendar(e: e, p: p, maxPills: pills)
            if large {
                // today's list follows straight on from the calendar; any spare room goes above the wash
                Rectangle().fill(p.line).frame(height: 0.5).padding(.top, 12)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Today")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(p.ink)
                    Text(e.spokenDate)
                        .font(F.body(12))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
                .padding(.top, 10)
                Group {
                    if e.jobsLeft == 0 {
                        Message(e: e, p: p, size: 14, centred: false)
                    } else {
                        JobList(e: e, p: p, limit: limit, size: 13, spacing: 7, jobsOnly: true)
                    }
                }
                .padding(.top, 8)
            }
            Spacer(minLength: large ? 4 : 5)   // keeps a "+N" clear of the words on the wash
            BottomLine(p: p, style: .wash, leftWidth: large ? 122 : 0) {
                // just the words on the wash (the bar didn't sit well on it)
                if e.total > 0 {
                    Text(e.doneCount == 0 ? (e.total == 1 ? "1 job today" : "\(e.total) jobs today") : "\(e.doneCount) of \(e.total) done")
                        .font(F.body(11))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
            } mid: {
                if !large {
                    let n = weekEvents
                    Text(n == 0 ? "No events this week" : n == 1 ? "1 event this week" : "\(n) events this week")
                        .font(F.body(11))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
            }
        }
    }
}

struct WeekEntryView: View {
    let e: DayEntry
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let t = e.data?.theme ?? Store.defaultTheme
        let p = palette(t, scheme: scheme)
        let dark = t.mode == "dark" || (t.mode != "light" && scheme == .dark)
        Group {
            if e.data == nil {
                NoData(p: p)
            } else {
                WeekView(e: e, p: p, large: family == .systemLarge || family == .systemExtraLarge)
            }
        }
        .modifier(WidgetBg(p: p, accessory: false, dark: dark))
        .widgetURL(weekURL)
    }
}

struct WeekWidget: Widget {
    let kind = "MumBrainWeek"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            WeekEntryView(e: entry)
        }
        .configurationDisplayName("Week")
        .description("Your week's events at a glance, Monday to Sunday. The large size adds today's jobs underneath. Tap to open Week.")
        .supportedFamilies([.systemMedium, .systemLarge])   // v1.35.8: medium (events only) back
    }
}

@main
struct AppWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WeekWidget()   // v1.35.6: "Today · Simple" removed to keep the choice simple
    }
}
