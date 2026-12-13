package com.gmoghul.mumbrainsorted;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

// Android side of the app's WidgetBridge (the iPhone one is ios-widget/App/WidgetBridgePlugin.swift).
// The app hands over a small summary of the next days' jobs as JSON (widgetData() in index.html);
// it's kept on the phone and the home-screen widgets are redrawn from it.
@CapacitorPlugin(name = "WidgetBridge")
public class WidgetBridgePlugin extends Plugin {

    @PluginMethod
    public void set(PluginCall call) {
        String json = call.getString("json", "");
        getContext().getSharedPreferences(MbWidgets.PREFS, 0).edit().putString("widget", json).apply();
        MbWidgets.updateAll(getContext());
        call.resolve();
    }

    // Shared-list notification key: only used by the iPhone's notification extension for now.
    @PluginMethod
    public void setNotify(PluginCall call) {
        call.resolve();
    }

    // Jobs ticked off on the widget (not on Android yet): always none.
    @PluginMethod
    public void takeTicks(PluginCall call) {
        JSObject r = new JSObject();
        r.put("ticks", "[]");
        call.resolve(r);
    }

    // Jobs added by Siri or the Share sheet (iPhone only): always none.
    @PluginMethod
    public void takeAdds(PluginCall call) {
        JSObject r = new JSObject();
        r.put("adds", "[]");
        call.resolve(r);
    }
}
