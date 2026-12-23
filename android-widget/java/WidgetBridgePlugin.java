package com.gmoghul.mumbrainsorted;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import androidx.activity.result.ActivityResult;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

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

    // The key that unscrambles shared-list notifications (used by MbMessagingService).
    // Empty clears it (left the family, or notifications switched off).
    @PluginMethod
    public void setNotify(PluginCall call) {
        String key = call.getString("key", "");
        android.content.SharedPreferences.Editor e = getContext().getSharedPreferences(MbWidgets.PREFS, 0).edit();
        if (key == null || key.isEmpty()) e.remove("notifyKey"); else e.putString("notifyKey", key);
        e.apply();
        call.resolve();
    }

    // Jobs ticked off on the widget, waiting for the app (it applies them when it opens).
    @PluginMethod
    public void takeTicks(PluginCall call) {
        JSObject r = new JSObject();
        r.put("ticks", MbWidgets.takeTicks(getContext()));
        call.resolve(r);
    }

    // Jobs added by Siri or the Share sheet (iPhone only): always none.
    @PluginMethod
    public void takeAdds(PluginCall call) {
        JSObject r = new JSObject();
        r.put("adds", "[]");
        call.resolve(r);
    }

    // Backup file (Android): opens the phone's own "Save to" screen, so it can go in Downloads, a folder or Google Drive.
    // (Android apps can't use the website share sheet that the iPhone uses for this.)
    @PluginMethod
    public void saveFile(PluginCall call) {
        Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("application/json");
        i.putExtra(Intent.EXTRA_TITLE, call.getString("name", "backup.json"));
        startActivityForResult(call, i, "fileSaved");
    }

    @ActivityCallback
    private void fileSaved(PluginCall call, ActivityResult result) {
        if (call == null) return;
        if (result.getResultCode() != Activity.RESULT_OK || result.getData() == null || result.getData().getData() == null) {
            call.reject("Not saved", "cancelled");
            return;
        }
        Uri u = result.getData().getData();
        try (OutputStream o = getContext().getContentResolver().openOutputStream(u, "wt")) {
            o.write(call.getString("json", "").getBytes(StandardCharsets.UTF_8));
            call.resolve();
        } catch (Exception e) {
            call.reject("Couldn't save", "failed");
        }
    }

    // Height of the phone's own button/gesture bar at the bottom, in the page's units. The keyboard's height
    // includes it, but the page already stops above it, so the app takes it off when lifting the add bar.
    @PluginMethod
    public void insets(PluginCall call) {
        JSObject r = new JSObject();
        float d = getContext().getResources().getDisplayMetrics().density;
        int nav = 0;
        try {
            androidx.core.view.WindowInsetsCompat w = androidx.core.view.ViewCompat.getRootWindowInsets(getActivity().getWindow().getDecorView());
            if (w != null) nav = w.getInsets(androidx.core.view.WindowInsetsCompat.Type.navigationBars()).bottom;
        } catch (Exception e) { }
        r.put("nav", nav / d);
        call.resolve(r);
    }

    // The phone's own font size (Settings › Display › Font size and style), 1 = standard. The app scales its text
    // and spacing from it, the same way the iPhone app follows the iPhone's Text Size.
    @PluginMethod
    public void fontScale(PluginCall call) {
        JSObject r = new JSObject();
        float k = 1f;
        try { k = getContext().getResources().getConfiguration().fontScale; } catch (Exception e) { }
        r.put("k", k);
        call.resolve(r);
    }

    // Snap & Sort: something shared to Mum Brain from another app (see MbShare). "" when there's nothing;
    // {"k":"reading"} while a picture is still being read; otherwise text, or the lines read from a picture.
    @PluginMethod
    public void takeShare(PluginCall call) {
        JSObject r = new JSObject();
        r.put("s", MbShare.take(getContext()));
        call.resolve(r);
    }

    // Share & Invite: open the phone's Share menu with the message (and an event's calendar invite)
    @PluginMethod
    public void share(PluginCall call) {
        try {
            MbShare.shareOut(getActivity(), call.getString("text", ""), call.getString("file", ""),
                    call.getString("name", ""), call.getString("mime", ""));
            call.resolve();
        } catch (Exception e) {
            call.reject("Couldn't open the Share menu", "failed");
        }
    }
}
