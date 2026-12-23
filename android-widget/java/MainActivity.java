package com.gmoghul.mumbrainsorted;

import android.content.Intent;
import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(WidgetBridgePlugin.class); // home-screen widgets, Snap & Sort, Share & Invite
        registerPlugin(CalendarPeekPlugin.class); // the phone's calendars next to Mum Brain's events
        super.onCreate(savedInstanceState);
        takeShared(getIntent());
        // The app scales itself from the phone's font size (see fontScale in WidgetBridgePlugin), so stop the
        // web view also enlarging the text on its own, which would make text bigger than its rows.
        // The app also scales the whole page from the font size, through the page's viewport, which needs wide viewport on.
        try {
            android.webkit.WebSettings w = getBridge().getWebView().getSettings();
            w.setTextZoom(100);
            w.setUseWideViewPort(true);
            w.setLoadWithOverviewMode(false);
        } catch (Exception ignored) { }
    }

    // something shared to Mum Brain while it was already open
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        takeShared(intent);
    }

    private void takeShared(Intent i) {
        if (i == null) return;
        String a = i.getAction();
        if (Intent.ACTION_SEND.equals(a) || Intent.ACTION_SEND_MULTIPLE.equals(a)) {
            MbShare.handle(this, i);
            setIntent(new Intent(this, MainActivity.class)); // so turning the phone doesn't share it twice
        }
    }

    @Override
    public void onPause() {
        super.onPause();
        MbWidgets.updateAll(this); // a new day or greeting shows as soon as the app is closed
    }
}
