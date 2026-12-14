package com.gmoghul.mumbrainsorted;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;

// "Week" widget: the month, Monday to Sunday with events as bars (like the Events calendar); taller adds today's jobs.
public class WeekWidget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        for (int id : ids) MbWidgets.drawWeek(c, m, id);
    }

    @Override
    public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle o) {
        MbWidgets.drawWeek(c, m, id);
    }

    // a job's circle tapped on the widget: tick it off (the app picks it up when it opens)
    @Override
    public void onReceive(Context c, Intent i) {
        if (i != null && MbWidgets.TICK.equals(i.getAction())) { MbWidgets.onReceive(c, i); return; }
        super.onReceive(c, i);
    }
}
