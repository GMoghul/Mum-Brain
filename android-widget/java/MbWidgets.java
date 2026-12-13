package com.gmoghul.mumbrainsorted;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Bundle;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.text.style.RelativeSizeSpan;
import android.text.style.StrikethroughSpan;
import android.text.style.StyleSpan;
import android.view.View;
import android.widget.RemoteViews;

import org.json.JSONArray;
import org.json.JSONObject;

import java.text.SimpleDateFormat;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

// Draws the Android home-screen widgets from the summary the app saves (see WidgetBridgePlugin).
// Same data as the iPhone widgets (widgetData() in index.html): days = the next 8 days of jobs,
// wk = this week and next (Mon-Sun) with events and jobs, theme = the app's colours.
final class MbWidgets {
    static final String PREFS = "mb_widget";

    private static final int[] JOBS = {R.id.mb_j0, R.id.mb_j1, R.id.mb_j2, R.id.mb_j3, R.id.mb_j4};
    private static final int[] WD = {R.id.mb_wd0, R.id.mb_wd1, R.id.mb_wd2, R.id.mb_wd3, R.id.mb_wd4, R.id.mb_wd5, R.id.mb_wd6};
    private static final int[] WI = {R.id.mb_wi0, R.id.mb_wi1, R.id.mb_wi2, R.id.mb_wi3, R.id.mb_wi4, R.id.mb_wi5, R.id.mb_wi6};

    private MbWidgets() {}

    static class Theme {
        int bg = 0xFFFBFAF8, ink = 0xFF23201C, muted = 0xFF6B645B, accent = 0xFF3F6FB8, dot = 0xFFC9C3BA;
        int w1 = 0xFFB8A3E8, w2 = 0xFF93B6EE, w3 = 0xFF9DD3CE;
        int washAlpha = 150;
    }

    static JSONObject data(Context c) {
        try {
            String s = c.getSharedPreferences(PREFS, 0).getString("widget", "");
            return s == null || s.isEmpty() ? null : new JSONObject(s);
        } catch (Exception e) {
            return null;
        }
    }

    static void updateAll(Context c) {
        try {
            AppWidgetManager m = AppWidgetManager.getInstance(c);
            for (int id : m.getAppWidgetIds(new ComponentName(c, TodayWidget.class))) drawToday(c, m, id);
            for (int id : m.getAppWidgetIds(new ComponentName(c, WeekWidget.class))) drawWeek(c, m, id);
        } catch (Exception ignored) {
        }
    }

    private static int col(String s, int def) {
        try {
            return s == null || s.isEmpty() ? def : Color.parseColor(s);
        } catch (Exception e) {
            return def;
        }
    }

    static Theme theme(JSONObject d) {
        Theme t = new Theme();
        JSONObject o = d == null ? null : d.optJSONObject("theme");
        if (o == null) return t;
        t.bg = col(o.optString("bg"), t.bg);
        t.ink = col(o.optString("ink"), t.ink);
        t.muted = col(o.optString("muted"), t.muted);
        t.accent = col(o.optString("accent"), t.accent);
        JSONArray w = o.optJSONArray("w");
        if (w != null && w.length() >= 3) {
            // w = [top row, decorations, bottom row, middle row]
            t.w1 = col(w.optString(0), t.w1);
            t.w2 = col(w.length() >= 4 ? w.optString(3) : w.optString(1), t.w2);
            t.w3 = col(w.optString(2), t.w3);
        }
        double wash = o.optDouble("wash", 0.75);
        t.washAlpha = (int) Math.max(60, Math.min(255, 255 * wash * 0.8));
        return t;
    }

    private static String ymd(Date d) {
        return new SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(d);
    }

    private static PendingIntent link(Context c, String url, int code) {
        Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url), c, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(c, code, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    // card colour, the three painted rows and the round + button
    private static void frame(Context c, RemoteViews v, Theme t, String open) {
        v.setInt(R.id.mb_bg, "setColorFilter", t.bg);
        v.setInt(R.id.mb_w1, "setColorFilter", t.w1);
        v.setInt(R.id.mb_w2, "setColorFilter", t.w2);
        v.setInt(R.id.mb_w3, "setColorFilter", t.w3);
        v.setInt(R.id.mb_w1, "setImageAlpha", t.washAlpha);
        v.setInt(R.id.mb_w2, "setImageAlpha", t.washAlpha);
        v.setInt(R.id.mb_w3, "setImageAlpha", t.washAlpha);
        v.setInt(R.id.mb_add_c, "setColorFilter", t.accent);
        v.setOnClickPendingIntent(R.id.mb_root, link(c, open, 1));
        v.setOnClickPendingIntent(R.id.mb_add, link(c, "mumbrain://add", 2));
    }

    private static void text(RemoteViews v, int id, CharSequence s, int colour) {
        v.setTextViewText(id, s);
        v.setTextColor(id, colour);
    }

    private static void span(SpannableStringBuilder b, String s, Object... what) {
        int a = b.length();
        b.append(s);
        for (Object w : what) b.setSpan(w, a, b.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
    }

    // ---------- Today ----------
    static void drawToday(Context c, AppWidgetManager m, int id) {
        try {
            Bundle o = m.getAppWidgetOptions(id);
            boolean wide = o != null && o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) >= 200;
            JSONObject d = data(c);
            Theme t = theme(d);
            RemoteViews v = new RemoteViews(c.getPackageName(), wide ? R.layout.mb_today_medium : R.layout.mb_today_small);
            frame(c, v, t, "mumbrain://today");

            Date now = new Date();
            text(v, R.id.mb_weekday, new SimpleDateFormat("EEEE", Locale.UK).format(now), wide ? t.muted : t.ink);
            text(v, R.id.mb_date, new SimpleDateFormat("d MMMM", Locale.UK).format(now), t.muted);

            JSONObject day = null;
            JSONArray days = d == null ? null : d.optJSONArray("days");
            String today = ymd(now);
            if (days != null) for (int i = 0; i < days.length(); i++) {
                JSONObject x = days.optJSONObject(i);
                if (x != null && today.equals(x.optString("d"))) { day = x; break; }
            }
            int n = day == null ? 0 : day.optInt("n"), nd = day == null ? 0 : day.optInt("nd"), left = n - nd;

            String count;
            if (d == null) count = "Open the app once";
            else if (n == 0) count = "No jobs today";
            else if (left == 0) count = "All done";
            else if (nd > 0) count = nd + " of " + n + " done";
            else count = n == 1 ? "1 job today" : n + " jobs today";
            text(v, R.id.mb_count, count, t.muted);

            if (wide) {
                int h = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
                text(v, R.id.mb_greet, (h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening") + "!", t.ink);
                JSONArray jobs = day == null ? null : day.optJSONArray("jobs");
                int shown = 0;
                if (jobs != null) for (int i = 0; i < jobs.length() && shown < JOBS.length; i++) {
                    JSONObject j = jobs.optJSONObject(i);
                    if (j == null || j.optBoolean("done")) continue; // like the iPhone: what's still to do
                    SpannableStringBuilder b = new SpannableStringBuilder();
                    span(b, "○  ", new ForegroundColorSpan(col(j.optString("c"), t.dot)), new StyleSpan(Typeface.BOLD));
                    span(b, j.optString("t"), new ForegroundColorSpan(t.ink));
                    String tm = j.optString("tm");
                    if (!tm.isEmpty()) span(b, "  " + tm, new ForegroundColorSpan(t.muted), new RelativeSizeSpan(0.85f));
                    v.setTextViewText(JOBS[shown], b);
                    v.setViewVisibility(JOBS[shown], View.VISIBLE);
                    shown++;
                }
                for (int i = shown; i < JOBS.length; i++) v.setViewVisibility(JOBS[i], View.GONE);
                if (shown == 0) {
                    text(v, R.id.mb_msg, d == null ? "Open the app once to see your jobs here." : n == 0 ? "Nothing planned" : "All done today", t.muted);
                    v.setViewVisibility(R.id.mb_msg, View.VISIBLE);
                } else {
                    v.setViewVisibility(R.id.mb_msg, View.GONE);
                }
                int more = left - shown;
                text(v, R.id.mb_more, more > 0 ? "+" + more + " more" : "", t.muted);
            }
            m.updateAppWidget(id, v);
        } catch (Exception ignored) {
        }
    }

    // ---------- This week ----------
    static void drawWeek(Context c, AppWidgetManager m, int id) {
        try {
            JSONObject d = data(c);
            Theme t = theme(d);
            RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.mb_week);
            frame(c, v, t, "mumbrain://week");
            Date now = new Date();
            text(v, R.id.mb_title, "This week", t.ink);
            text(v, R.id.mb_month, new SimpleDateFormat("MMMM", Locale.UK).format(now), t.muted);

            JSONArray wk = d == null ? null : d.optJSONArray("wk");
            String today = ymd(now);
            int at = -1;
            if (wk != null) for (int i = 0; i < wk.length(); i++) {
                JSONObject x = wk.optJSONObject(i);
                if (x != null && today.equals(x.optString("d"))) { at = i; break; }
            }
            int start = at < 0 ? -1 : (at / 7) * 7;

            // day labels come from the calendar, so they're right even before the app has sent anything
            Calendar cal = Calendar.getInstance();
            int back = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7; // days since Monday
            cal.add(Calendar.DAY_OF_MONTH, -back);
            SimpleDateFormat lab = new SimpleDateFormat("EEE d", Locale.UK);
            for (int r = 0; r < 7; r++) {
                boolean isToday = r == back;
                SpannableStringBuilder l = new SpannableStringBuilder();
                span(l, lab.format(cal.getTime()), new ForegroundColorSpan(isToday ? t.accent : t.muted));
                if (isToday) l.setSpan(new StyleSpan(Typeface.BOLD), 0, l.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
                v.setTextViewText(WD[r], l);
                cal.add(Calendar.DAY_OF_MONTH, 1);

                SpannableStringBuilder b = new SpannableStringBuilder();
                JSONObject x = start < 0 || wk == null ? null : wk.optJSONObject(start + r);
                if (x != null) {
                    int shown = 0;
                    JSONArray e = x.optJSONArray("e"), j = x.optJSONArray("j");
                    // events first (filled dot), then jobs still to do (open dot), like the iPhone's Week widget
                    if (e != null) for (int i = 0; i < e.length() && shown < 4; i++, shown++) item(b, e.optJSONObject(i), "● ", false, t);
                    if (j != null) for (int i = 0; i < j.length() && shown < 4; i++) {
                        JSONObject q = j.optJSONObject(i);
                        if (q == null || q.optBoolean("x")) continue;
                        item(b, q, "○ ", false, t);
                        shown++;
                    }
                    int more = x.optInt("n") - shown;
                    if (more > 0) span(b, "   +" + more, new ForegroundColorSpan(t.muted));
                }
                v.setTextViewText(WI[r], b);
                v.setTextColor(WI[r], t.ink);
            }
            m.updateAppWidget(id, v);
        } catch (Exception ignored) {
        }
    }

    private static void item(SpannableStringBuilder b, JSONObject o, String mark, boolean done, Theme t) {
        if (o == null) return;
        if (b.length() > 0) b.append("    ");
        span(b, mark, new ForegroundColorSpan(col(o.optString("c"), t.dot)));
        if (done) span(b, o.optString("t"), new ForegroundColorSpan(t.muted), new StrikethroughSpan());
        else span(b, o.optString("t"), new ForegroundColorSpan(t.ink));
    }
}
