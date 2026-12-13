package com.gmoghul.mumbrainsorted;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(WidgetBridgePlugin.class); // home-screen widgets
        super.onCreate(savedInstanceState);
    }

    @Override
    public void onPause() {
        super.onPause();
        MbWidgets.updateAll(this); // a new day or greeting shows as soon as the app is closed
    }
}
