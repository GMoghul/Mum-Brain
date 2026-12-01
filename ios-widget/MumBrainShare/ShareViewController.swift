// v1.47.0 Share sheet: "Mum Brain" in the iPhone's Share menu (Safari, WhatsApp, Mail, Notes, Messages…).
// Shows a small card: the job (editable), any extra text and link underneath, and where it goes
// (Brain dump, Today, Tomorrow or Shopping). Saving puts it in the shared App Group ("siriAdds", the same
// queue Siri uses); the app picks it up the next time it opens. Nothing leaves the phone.

import UIKit
import SwiftUI
import UniformTypeIdentifiers

let appGroup = "group.com.gmoghul.mumbrainsorted"

final class ShareModel: ObservableObject {
    @Published var title = ""
    @Published var note = ""
    @Published var link = ""
    @Published var place = "dump"
    @Published var ready = false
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

    var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let d = UserDefaults(suiteName: appGroup) else { close(false); return }
        var adds = (d.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        adds.append(["t": t, "n": note, "u": link, "w": place, "src": "share", "at": Date().timeIntervalSince1970])
        d.set(adds, forKey: "siriAdds")
        close(true)
    }
}

struct ShareView: View {
    @ObservedObject var model: ShareModel

    var body: some View {
        NavigationView {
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
                    Text("Add a day or time if you like, e.g. “Dentist Fri 3pm”.")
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
            .navigationTitle(model.appName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.close(false) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { model.save() }.font(.body.weight(.semibold)).disabled(!model.canSave)
                }
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(model.accent)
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
        let wait = DispatchGroup()
        for item in items {
            if let t = item.attributedContentText?.string, !t.isEmpty { texts.append(t) }
            for p in item.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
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
        wait.notify(queue: .main) { [weak self] in self?.model.fill(texts: texts, url: url) }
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
