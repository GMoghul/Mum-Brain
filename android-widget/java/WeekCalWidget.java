package com.gmoghul.mumbrainsorted;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;

// "Week" widget (calendar): the month, Monday to Sunday with events as bars, like the iPhone's medium Week widget.
// Stretched taller it adds today's jobs, the same as "Week and today".
public class WeekCalWidget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        for (int id : ids) MbWidgets.drawWeekCal(c, m, id);
    }

    @Override
    public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle o) {
        MbWidgets.drawWeekCal(c, m, id);
    }

    // a job's circle tapped on the widget: tick it off (the app picks it up when it opens)
    @Override
    public void onReceive(Context c, Intent i) {
        if (i != null && MbWidgets.TICK.equals(i.getAction())) { MbWidgets.onReceive(c, i); return; }
        super.onReceive(c, i);
    }
}
