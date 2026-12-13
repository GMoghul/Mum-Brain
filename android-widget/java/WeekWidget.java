package com.gmoghul.mumbrainsorted;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.os.Bundle;

// "This week" widget: Monday to Sunday, each day's events then jobs.
public class WeekWidget extends AppWidgetProvider {
    @Override
    public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        for (int id : ids) MbWidgets.drawWeek(c, m, id);
    }

    @Override
    public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle o) {
        MbWidgets.drawWeek(c, m, id);
    }
}
