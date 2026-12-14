package com.gmoghul.mumbrainsorted;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;

// "Today" widget: small (day, date and how many jobs) or, stretched wider, the jobs still to do, like the iPhone.
public class TodayWidget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        for (int id : ids) MbWidgets.drawToday(c, m, id);
    }

    @Override
    public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle o) {
        MbWidgets.drawToday(c, m, id);
    }

    // a job's circle tapped on the widget: tick it off (the app picks it up when it opens)
    @Override
    public void onReceive(Context c, Intent i) {
        if (i != null && MbWidgets.TICK.equals(i.getAction())) { MbWidgets.onReceive(c, i); return; }
        super.onReceive(c, i);
    }
}
