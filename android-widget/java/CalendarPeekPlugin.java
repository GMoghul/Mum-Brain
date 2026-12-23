package com.gmoghul.mumbrainsorted;

import android.Manifest;
import android.content.ContentResolver;
import android.database.Cursor;
import android.provider.CalendarContract;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

import org.json.JSONArray;
import org.json.JSONObject;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import java.util.TimeZone;

// Calendar peek on Android: the phone's own calendars (Google Calendar, Samsung Calendar, Outlook, work...)
// show next to Mum Brain's events, read only - nothing is ever added, changed or copied into them.
// Same calls and answers as the iPhone's CalendarPeekPlugin.swift, so the app's code is shared:
//   status()               -> access ("full", "none", "denied")
//   setup()                -> asks for Calendar access (once), then the same as status()
//   calendars()            -> JSON [{id, t (title), c (hex colour), s (account)}]
//   events(from, to, off)  -> events between two "yyyy-MM-dd" days, leaving out calendars in off (ids),
//                             as JSON [{id, cal, t, d, e, tm, et, ad (all day), loc}]
@CapacitorPlugin(name = "CalendarPeek", permissions = {
        @Permission(strings = {Manifest.permission.READ_CALENDAR}, alias = "calendar")
})
public class CalendarPeekPlugin extends Plugin {

    private String access() {
        PermissionState s = getPermissionState("calendar");
        if (s == PermissionState.GRANTED) return "full";
        if (s == PermissionState.DENIED) return "denied";
        return "none";
    }

    @PluginMethod
    public void status(PluginCall call) {
        JSObject r = new JSObject();
        r.put("access", access());
        call.resolve(r);
    }

    @PluginMethod
    public void setup(PluginCall call) {
        if ("full".equals(access())) { status(call); return; }
        requestPermissionForAlias("calendar", call, "afterAsk");
    }

    @PermissionCallback
    private void afterAsk(PluginCall call) {
        JSObject r = new JSObject();
        r.put("access", access());
        call.resolve(r);
    }

    private static String hex(int c) {
        return String.format(Locale.UK, "#%02X%02X%02X", (c >> 16) & 255, (c >> 8) & 255, c & 255);
    }

    @PluginMethod
    public void calendars(PluginCall call) {
        JSObject r = new JSObject();
        JSONArray out = new JSONArray();
        if (!"full".equals(access())) { r.put("items", "[]"); call.resolve(r); return; }
        String[] cols = {CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.CALENDAR_COLOR, CalendarContract.Calendars.ACCOUNT_NAME, CalendarContract.Calendars.VISIBLE};
        try (Cursor q = getContext().getContentResolver().query(CalendarContract.Calendars.CONTENT_URI, cols, null, null, null)) {
            while (q != null && q.moveToNext()) {
                if (q.getInt(4) == 0) continue; // hidden in the phone's own calendar app
                JSONObject o = new JSONObject();
                o.put("id", String.valueOf(q.getLong(0)));
                String t = q.getString(1);
                o.put("t", t == null ? "Calendar" : t);
                o.put("c", hex(q.getInt(2)));
                String a = q.getString(3);
                o.put("s", a == null || a.equals(t) ? "" : a);
                out.put(o);
            }
        } catch (Exception ignored) {
        }
        r.put("items", out.toString());
        call.resolve(r);
    }

    @PluginMethod
    public void events(PluginCall call) {
        JSObject r = new JSObject();
        if (!"full".equals(access())) { r.put("items", "[]"); call.resolve(r); return; }
        Set<String> off = new HashSet<>();
        try {
            JSArray a = call.getArray("off");
            if (a != null) for (int i = 0; i < a.length(); i++) off.add(String.valueOf(a.get(i)));
        } catch (Exception ignored) {
        }
        SimpleDateFormat day = new SimpleDateFormat("yyyy-MM-dd", Locale.UK);
        SimpleDateFormat dayUtc = new SimpleDateFormat("yyyy-MM-dd", Locale.UK);
        dayUtc.setTimeZone(TimeZone.getTimeZone("UTC")); // all-day events are kept in UTC
        SimpleDateFormat tm = new SimpleDateFormat("HH:mm", Locale.UK);
        JSONArray out = new JSONArray();
        try {
            Date from = day.parse(call.getString("from", ""));
            Date toDay = day.parse(call.getString("to", ""));
            Calendar c = Calendar.getInstance();
            c.setTime(toDay);
            c.add(Calendar.DAY_OF_MONTH, 1);
            String[] cols = {CalendarContract.Instances.EVENT_ID, CalendarContract.Instances.BEGIN, CalendarContract.Instances.END,
                    CalendarContract.Instances.TITLE, CalendarContract.Instances.ALL_DAY, CalendarContract.Instances.CALENDAR_ID,
                    CalendarContract.Instances.EVENT_LOCATION, CalendarContract.Instances.STATUS};
            ContentResolver cr = getContext().getContentResolver();
            try (Cursor q = CalendarContract.Instances.query(cr, cols, from.getTime(), c.getTimeInMillis())) {
                while (q != null && q.moveToNext()) {
                    String cal = String.valueOf(q.getLong(5));
                    if (off.contains(cal)) continue;
                    if (!q.isNull(7) && q.getInt(7) == CalendarContract.Instances.STATUS_CANCELED) continue;
                    String title = q.getString(3) == null ? "" : q.getString(3).trim();
                    if (title.isEmpty()) continue;
                    long b = q.getLong(1), en = q.getLong(2);
                    boolean allDay = q.getInt(4) != 0;
                    JSONObject o = new JSONObject();
                    o.put("id", q.getLong(0) + "@" + (b / 1000));
                    o.put("cal", cal);
                    o.put("t", title);
                    if (allDay) {
                        String d = dayUtc.format(new Date(b));
                        o.put("d", d);
                        o.put("ad", true);
                        String last = dayUtc.format(new Date(Math.max(b, en - 1000))); // ends at midnight after its last day
                        if (last.compareTo(d) > 0) o.put("e", last);
                    } else {
                        String d = day.format(new Date(b));
                        o.put("d", d);
                        o.put("tm", tm.format(new Date(b)));
                        String last = day.format(new Date(Math.max(b, en - 1000)));
                        if (last.compareTo(d) > 0) o.put("e", last);
                        o.put("et", tm.format(new Date(en)));
                    }
                    String loc = q.getString(6);
                    if (loc != null && !loc.trim().isEmpty()) o.put("loc", loc.trim());
                    out.put(o);
                }
            }
        } catch (Exception ignored) {
        }
        r.put("items", out.toString());
        call.resolve(r);
    }
}
