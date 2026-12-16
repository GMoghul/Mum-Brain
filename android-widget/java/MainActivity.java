package com.gmoghul.mumbrainsorted;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(WidgetBridgePlugin.class); // home-screen widgets
        super.onCreate(savedInstanceState);
        // The app scales itself from the phone's font size (see fontScale in WidgetBridgePlugin), so stop the
        // web view also enlarging the text on its own, which would make text bigger than its rows.
        try { getBridge().getWebView().getSettings().setTextZoom(100); } catch (Exception ignored) { }
    }

    @Override
    public void onPause() {
        super.onPause();
        MbWidgets.updateAll(this); // a new day or greeting shows as soon as the app is closed
    }
}
