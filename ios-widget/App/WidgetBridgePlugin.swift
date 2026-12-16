import Foundation
import Capacitor
import WidgetKit

// Hands the widget its summary of jobs through the shared App Group, then asks iPhone to redraw it.
@objc(WidgetBridgePlugin)
public class WidgetBridgePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "WidgetBridgePlugin"
    public let jsName = "WidgetBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "set", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setNotify", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takeTicks", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "takeAdds", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "peekAdds", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clearAdds", returnType: CAPPluginReturnPromise)
    ]

    static let group = "group.com.gmoghul.mumbrainsorted"

    @objc func set(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else {
            call.reject("Missing json")
            return
        }
        UserDefaults(suiteName: WidgetBridgePlugin.group)?.set(json, forKey: "widget")
        WidgetCenter.shared.reloadAllTimelines()
        call.resolve()
    }

    // The key that unscrambles shared-change notifications, for the notification extension.
    // Empty clears it (left the family, or notifications switched off).
    @objc func setNotify(_ call: CAPPluginCall) {
        let key = call.getString("key") ?? ""
        let d = UserDefaults(suiteName: WidgetBridgePlugin.group)
        if key.isEmpty { d?.removeObject(forKey: "notifyKey") } else { d?.set(key, forKey: "notifyKey") }
        call.resolve()
    }

    // Jobs ticked (or unticked) on the widget since the app was last open. Handed over once, then cleared.
    @objc func takeTicks(_ call: CAPPluginCall) {
        let d = UserDefaults(suiteName: WidgetBridgePlugin.group)
        let ticks = (d?.array(forKey: "widgetTicks") as? [[String: Any]]) ?? []
        d?.removeObject(forKey: "widgetTicks")
        let data = (try? JSONSerialization.data(withJSONObject: ticks)) ?? Data("[]".utf8)
        call.resolve(["ticks": String(data: data, encoding: .utf8) ?? "[]"])
    }

    // v1.46.0: jobs added with Siri since the app was last open. Handed over once, then cleared.
    @objc func takeAdds(_ call: CAPPluginCall) {
        let d = UserDefaults(suiteName: WidgetBridgePlugin.group)
        let adds = (d?.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        d?.removeObject(forKey: "siriAdds")
        let data = (try? JSONSerialization.data(withJSONObject: adds)) ?? Data("[]".utf8)
        call.resolve(["adds": String(data: data, encoding: .utf8) ?? "[]"])
    }

    // v1.80.8: two-step hand-over so a Siri job can't be lost. takeAdds cleared the jobs before the app had saved them,
    // so if Siri woke the app in the background and iPhone closed it again straight after, the job vanished.
    // Now the app reads them (peekAdds), saves them, then clears only what it has saved (clearAdds upTo the newest "at").
    @objc func peekAdds(_ call: CAPPluginCall) {
        let adds = (UserDefaults(suiteName: WidgetBridgePlugin.group)?.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        let data = (try? JSONSerialization.data(withJSONObject: adds)) ?? Data("[]".utf8)
        call.resolve(["adds": String(data: data, encoding: .utf8) ?? "[]"])
    }

    @objc func clearAdds(_ call: CAPPluginCall) {
        let upTo = call.getDouble("upTo") ?? 0
        let d = UserDefaults(suiteName: WidgetBridgePlugin.group)
        let adds = (d?.array(forKey: "siriAdds") as? [[String: Any]]) ?? []
        let keep = adds.filter { (($0["at"] as? Double) ?? 0) > upTo }
        if keep.isEmpty { d?.removeObject(forKey: "siriAdds") } else { d?.set(keep, forKey: "siriAdds") }
        call.resolve()
    }
}
