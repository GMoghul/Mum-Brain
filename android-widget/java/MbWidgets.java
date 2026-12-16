package com.gmoghul.mumbrainsorted;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.View;
import android.widget.RemoteViews;

import org.json.JSONArray;
import org.json.JSONObject;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.Locale;

// Android home-screen widgets, drawn as pictures so they look the same as the iPhone ones
// (MbDraw does the layout). The app saves a summary of the coming days (widgetData() in index.html,
// via WidgetBridgePlugin); the widgets redraw from it. Tapping a job's circle ticks it off; the app
// picks the tick up next time it opens (takeTicks), like on the iPhone.
final class MbWidgets {
    static final String PREFS = "mb_widget";
    static final String TICK = "com.gmoghul.mumbrainsorted.WIDGET_TICK";

    private static final int[] SLOTS = {R.id.mb_t0, R.id.mb_t1, R.id.mb_t2, R.id.mb_t3, R.id.mb_t4, R.id.mb_t5, R.id.mb_t6};

    private MbWidgets() {}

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
            for (int id : m.getAppWidgetIds(new ComponentName(c, WeekCalWidget.class))) drawWeekCal(c, m, id);
        } catch (Exception ignored) {
        }
    }

    static void drawToday(Context c, AppWidgetManager m, int id) { draw(c, m, id, false, TodayWidget.class); }
    static void drawWeek(Context c, AppWidgetManager m, int id) { draw(c, m, id, true, WeekWidget.class); }
    static void drawWeekCal(Context c, AppWidgetManager m, int id) { draw(c, m, id, true, WeekCalWidget.class); }

    // ---------- the app's summary → MbDraw.Data ----------
    static MbDraw.Data model(JSONObject j, Date now) {
        MbDraw.Data d = new MbDraw.Data();
        String today = new SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(now);
        d.day = today;
        if (j == null) return d;
        d.has = true;
        d.dump = j.optInt("dump");
        d.late = j.optInt("late");
        JSONObject t = j.optJSONObject("theme");
        if (t != null) {
            d.ink = t.optString("ink");
            d.muted = t.optString("muted");
            d.line = t.optString("line");
            d.mode = t.optString("mode", "light");
            d.font = t.optString("font", "sfround");
        }
        JSONArray days = j.optJSONArray("days");
        if (days != null) for (int i = 0; i < days.length(); i++) {
            JSONObject x = days.optJSONObject(i);
            if (x == null || !today.equals(x.optString("d"))) continue;
            d.n = x.optInt("n", -1);
            d.nd = x.optInt("nd", -1);
            JSONArray jobs = x.optJSONArray("jobs");
            if (jobs != null) for (int k = 0; k < jobs.length(); k++) {
                JSONObject q = jobs.optJSONObject(k);
                if (q == null || q.optBoolean("ev")) continue;
                MbDraw.Job jb = new MbDraw.Job();
                jb.id = q.optString("id");
                jb.t = q.optString("t");
                jb.tm = q.optString("tm");
                jb.c = q.optString("c");
                jb.done = q.optBoolean("done");
                d.jobs.add(jb);
            }
            break;
        }
        // this week's events: laid out as bars by the app (wl); older versions only sent wk (one pill per day)
        java.util.Calendar cal = java.util.Calendar.getInstance();
        cal.setTime(now);
        cal.add(java.util.Calendar.DAY_OF_MONTH, -((cal.get(java.util.Calendar.DAY_OF_WEEK) + 5) % 7));
        String mon = new SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(cal.getTime());
        d.bars = new ArrayList<>();
        JSONArray wl = j.optJSONArray("wl");
        boolean found = false;
        if (wl != null) for (int i = 0; i < wl.length(); i++) {
            JSONObject w = wl.optJSONObject(i);
            if (w == null || !mon.equals(w.optString("w"))) continue;
            found = true;
            JSONArray b = w.optJSONArray("b");
            if (b != null) for (int k = 0; k < b.length(); k++) {
                JSONObject q = b.optJSONObject(k);
                if (q == null) continue;
                MbDraw.Bar bar = new MbDraw.Bar();
                bar.t = q.optString("t");
                bar.c = q.optString("c");
                bar.s = q.optInt("s");
                bar.e = q.optInt("e");
                bar.r = q.optInt("r");
                d.bars.add(bar);
            }
        }
        JSONArray wk = j.optJSONArray("wk");
        if (!found && wk != null) {
            for (int i = 0; i < wk.length(); i++) {
                JSONObject x = wk.optJSONObject(i);
                if (x == null) continue;
                String dd = x.optString("d");
                int col = -1;
                for (int k = 0; k < 7; k++) {
                    java.util.Calendar cc = (java.util.Calendar) cal.clone();
                    cc.add(java.util.Calendar.DAY_OF_MONTH, k);
                    if (new SimpleDateFormat("yyyy-MM-dd", Locale.UK).format(cc.getTime()).equals(dd)) { col = k; break; }
                }
                if (col < 0) continue;
                JSONArray e = x.optJSONArray("e");
                if (e != null) for (int k = 0; k < e.length(); k++) {
                    JSONObject q = e.optJSONObject(k);
                    if (q == null) continue;
                    MbDraw.Bar bar = new MbDraw.Bar();
                    bar.t = q.optString("t");
                    bar.c = q.optString("c");
                    bar.s = col;
                    bar.e = col;
                    bar.r = k;
                    d.bars.add(bar);
                }
            }
        }
        return d;
    }

    // ---------- drawing ----------
    private static void draw(Context c, AppWidgetManager m, int id, boolean week, Class<?> who) {
        try {
            float dens = c.getResources().getDisplayMetrics().density;
            Bundle o = m.getAppWidgetOptions(id);
            // portrait phone: width = the smallest width, height = the tallest height
            int wdp = o == null ? 0 : o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0);
            int hdp = o == null ? 0 : o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0);
            if (wdp <= 0) wdp = week ? 360 : 170;
            if (hdp <= 0) hdp = week ? 380 : 170;

            float radius = 24;
            if (Build.VERSION.SDK_INT >= 31) {
                try { radius = c.getResources().getDimension(android.R.dimen.system_app_widget_background_radius) / dens; } catch (Exception ignored) {}
            }
            // Which layout: like the iPhone's sizes. Week: calendar only when wide and short, calendar + today when tall.
            boolean large = week && hdp >= wdp * 0.9f;
            boolean wide = !week && wdp >= 200;
            // Lay out at the iPhone widget's own size, then scale the whole picture up or down to fill the widget,
            // so text, circles and spacing grow together when it's stretched (as on the iPhone) instead of leaving gaps.
            float refW, refH;
            if (week) { refW = 338; refH = large ? 354 : 158; }
            else if (wide) { refW = 338; refH = 158; }
            else { refW = 158; refH = 158; }
            float k = Math.min(wdp / refW, hdp / refH);
            k = Math.max(0.8f, Math.min(1.6f, k));
            float lw = wdp / k, lh = hdp / k;
            // keep the picture a sensible size (widgets have a memory limit)
            float scale = dens;
            float px = wdp * hdp * scale * scale;
            if (px > 1_400_000f) scale = (float) Math.sqrt(1_400_000f / (wdp * hdp));
            Bitmap bmp = Bitmap.createBitmap(Math.max(1, Math.round(wdp * scale)), Math.max(1, Math.round(hdp * scale)), Bitmap.Config.ARGB_8888);
            Canvas cv = new Canvas(bmp);
            boolean night = (c.getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
            Date now = new Date();
            MbDraw.Data d = model(data(c), now);
            MbDraw dr = new MbDraw(new Gfx(c, cv, scale * k), d, now, lw, lh, radius / k, night);
            if (week) dr.week(large);
            else if (wide) dr.todayMedium();
            else dr.todaySmall();

            RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.mb_canvas);
            v.setImageViewBitmap(R.id.mb_img, bmp);
            v.setOnClickPendingIntent(R.id.mb_root, link(c, week ? "mumbrain://week" : "mumbrain://today", week ? 11 : 1));
            v.setOnClickPendingIntent(R.id.mb_add, link(c, "mumbrain://add", 2));
            // the + button's tap area follows the + as it grows
            if (Build.VERSION.SDK_INT >= 31) {
                v.setViewLayoutWidth(R.id.mb_add, 44 * k, TypedValue.COMPLEX_UNIT_DIP);
                v.setViewLayoutHeight(R.id.mb_add, 44 * k, TypedValue.COMPLEX_UNIT_DIP);
                v.setViewLayoutMargin(R.id.mb_add, RemoteViews.MARGIN_RIGHT, 7 * k, TypedValue.COMPLEX_UNIT_DIP);
                v.setViewLayoutMargin(R.id.mb_add, RemoteViews.MARGIN_BOTTOM, 7 * k, TypedValue.COMPLEX_UNIT_DIP);
            }
            // the tick circles: each a small tap area laid over the picture (Android 12 and later)
            int n = 0;
            if (Build.VERSION.SDK_INT >= 31) {
                for (MbDraw.Tap t : dr.taps) {
                    if (n >= SLOTS.length) break;
                    int s = SLOTS[n];
                    v.setViewLayoutWidth(s, t.w * k, TypedValue.COMPLEX_UNIT_DIP);
                    v.setViewLayoutHeight(s, t.h * k, TypedValue.COMPLEX_UNIT_DIP);
                    v.setViewLayoutMargin(s, RemoteViews.MARGIN_LEFT, t.x * k, TypedValue.COMPLEX_UNIT_DIP);
                    v.setViewLayoutMargin(s, RemoteViews.MARGIN_TOP, t.y * k, TypedValue.COMPLEX_UNIT_DIP);
                    Intent i = new Intent(c, who).setAction(TICK)
                            .setData(Uri.parse("mbtick://" + id + "/" + n))
                            .putExtra("id", t.id).putExtra("day", t.day);
                    v.setOnClickPendingIntent(s, PendingIntent.getBroadcast(c, 1000 + id * 10 + n, i,
                            PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
                    v.setViewVisibility(s, View.VISIBLE);
                    n++;
                }
            }
            for (int i = n; i < SLOTS.length; i++) v.setViewVisibility(SLOTS[i], View.GONE);
            m.updateAppWidget(id, v);
        } catch (Exception ignored) {
        }
    }

    private static PendingIntent link(Context c, String url, int code) {
        Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url), c, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(c, code, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    // ---------- ticking a job off from the widget ----------
    static void onReceive(Context c, Intent i) {
        if (i == null || !TICK.equals(i.getAction())) return;
        String id = i.getStringExtra("id"), day = i.getStringExtra("day");
        if (id == null || day == null) return;
        try {
            android.content.SharedPreferences p = c.getSharedPreferences(PREFS, 0);
            boolean nowDone = true;
            JSONObject root = data(c);
            if (root != null) {
                JSONArray days = root.optJSONArray("days");
                if (days != null) for (int k = 0; k < days.length(); k++) {
                    JSONObject x = days.optJSONObject(k);
                    if (x == null || !day.equals(x.optString("d"))) continue;
                    JSONArray jobs = x.optJSONArray("jobs");
                    if (jobs != null) for (int q = 0; q < jobs.length(); q++) {
                        JSONObject jb = jobs.optJSONObject(q);
                        if (jb == null || !id.equals(jb.optString("id"))) continue;
                        nowDone = !jb.optBoolean("done");
                        jb.put("done", nowDone);
                        if (x.has("nd")) x.put("nd", Math.max(0, x.optInt("nd") + (nowDone ? 1 : -1)));
                    }
                }
            }
            JSONArray ticks;
            try { ticks = new JSONArray(p.getString("ticks", "[]")); } catch (Exception e) { ticks = new JSONArray(); }
            JSONArray keep = new JSONArray();
            for (int k = 0; k < ticks.length(); k++) {
                JSONObject t = ticks.optJSONObject(k);
                if (t != null && !(id.equals(t.optString("id")) && day.equals(t.optString("d")))) keep.put(t);
            }
            JSONObject t = new JSONObject();
            t.put("id", id);
            t.put("d", day);
            t.put("done", nowDone);
            t.put("at", System.currentTimeMillis() / 1000.0);
            keep.put(t);
            android.content.SharedPreferences.Editor e = p.edit().putString("ticks", keep.toString());
            if (root != null) e.putString("widget", root.toString());
            e.apply();
        } catch (Exception ignored) {
        }
        updateAll(c);
    }

    // the app collects the ticks when it opens
    static String takeTicks(Context c) {
        android.content.SharedPreferences p = c.getSharedPreferences(PREFS, 0);
        String s = p.getString("ticks", "[]");
        p.edit().remove("ticks").apply();
        return s == null ? "[]" : s;
    }

    // ---------- MbCanvas on an Android Canvas ----------
    static final class Gfx implements MbCanvas {
        private static Typeface[] faces;
        private static Bitmap icon, mark;
        private final Canvas cv;
        private final float s;
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint txt = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG);

        Gfx(Context c, Canvas cv, float scale) {
            this.cv = cv;
            this.s = scale;
            stroke.setStyle(Paint.Style.STROKE);
            if (faces == null) {
                Typeface[] f = new Typeface[9];
                f[SYS] = Typeface.create("sans-serif", Typeface.NORMAL);
                f[SYS_MED] = Typeface.create("sans-serif-medium", Typeface.NORMAL);
                f[SYS_SEMI] = Build.VERSION.SDK_INT >= 28 ? Typeface.create(Typeface.DEFAULT, 600, false) : f[SYS_MED];
                f[NEWS_MED_IT] = font(c, R.font.mb_newsreader_mediumitalic, Typeface.create(Typeface.SERIF, Typeface.ITALIC));
                f[NEWS_REG] = font(c, R.font.mb_newsreader_regular, Typeface.SERIF);
                f[FRAUN_IT] = font(c, R.font.mb_fraunces_italic, Typeface.create(Typeface.SERIF, Typeface.ITALIC));
                f[FRAUN_SEMI] = font(c, R.font.mb_fraunces_semibold, Typeface.create(Typeface.SERIF, Typeface.BOLD));
                f[FIG_MED] = font(c, R.font.mb_figtree_medium, f[SYS]);
                f[FIG_SEMI] = font(c, R.font.mb_figtree_semibold, f[SYS_MED]);
                faces = f;
            }
            if (icon == null) icon = BitmapFactory.decodeResource(c.getResources(), R.drawable.mb_brain);
            if (mark == null) mark = BitmapFactory.decodeResource(c.getResources(), R.drawable.mb_brain_mark);
        }

        private static Typeface font(Context c, int res, Typeface def) {
            if (Build.VERSION.SDK_INT < 26) return def;
            try { Typeface t = c.getResources().getFont(res); return t == null ? def : t; } catch (Exception e) { return def; }
        }

        private RectF r(float x, float y, float w, float h) { return new RectF(x * s, y * s, (x + w) * s, (y + h) * s); }

        public void rrect(float x, float y, float w, float h, float rr, int argb) {
            fill.setShader(null); fill.setMaskFilter(null); fill.setColor(argb);
            cv.drawRoundRect(r(x, y, w, h), rr * s, rr * s, fill);
        }
        public void rrectStroke(float x, float y, float w, float h, float rr, float lw, int argb) {
            stroke.setColor(argb); stroke.setStrokeWidth(lw * s);
            float k = lw / 2;
            cv.drawRoundRect(r(x + k, y + k, w - lw, h - lw), Math.max(0, rr - k) * s, Math.max(0, rr - k) * s, stroke);
        }
        public void rrectGrad(float x, float y, float w, float h, float rr, int[] colours) {
            fill.setMaskFilter(null);
            fill.setShader(new LinearGradient(x * s, 0, (x + w) * s, 0, colours, null, Shader.TileMode.CLAMP));
            cv.drawRoundRect(r(x, y, w, h), rr * s, rr * s, fill);
            fill.setShader(null);
        }
        public void rect(float x, float y, float w, float h, int argb) {
            fill.setShader(null); fill.setMaskFilter(null); fill.setColor(argb);
            cv.drawRect(r(x, y, w, h), fill);
        }
        public void circle(float cx, float cy, float rr, int argb) {
            fill.setShader(null); fill.setMaskFilter(null); fill.setColor(argb);
            cv.drawCircle(cx * s, cy * s, rr * s, fill);
        }
        public void ring(float cx, float cy, float rr, float lw, int argb) {
            stroke.setColor(argb); stroke.setStrokeWidth(lw * s);
            cv.drawCircle(cx * s, cy * s, rr * s, stroke);
        }
        public void line(float x1, float y1, float x2, float y2, float lw, int argb) {
            stroke.setColor(argb); stroke.setStrokeWidth(lw * s); stroke.setStrokeCap(Paint.Cap.ROUND);
            cv.drawLine(x1 * s, y1 * s, x2 * s, y2 * s, stroke);
            stroke.setStrokeCap(Paint.Cap.BUTT);
        }
        private Path path(float[] p, boolean close) {
            Path q = new Path();
            q.moveTo(p[0] * s, p[1] * s);
            for (int i = 2; i + 1 < p.length; i += 2) q.lineTo(p[i] * s, p[i + 1] * s);
            if (close) q.close();
            return q;
        }
        public void polyline(float[] xy, float lw, int argb) {
            stroke.setColor(argb); stroke.setStrokeWidth(lw * s);
            stroke.setStrokeCap(Paint.Cap.ROUND); stroke.setStrokeJoin(Paint.Join.ROUND);
            cv.drawPath(path(xy, false), stroke);
            stroke.setStrokeCap(Paint.Cap.BUTT); stroke.setStrokeJoin(Paint.Join.MITER);
        }
        public void polygon(float[] xy, int argb, float blur) {
            fill.setShader(null); fill.setColor(argb);
            fill.setMaskFilter(blur > 0 ? new BlurMaskFilter(blur * s, BlurMaskFilter.Blur.NORMAL) : null);
            cv.drawPath(path(xy, true), fill);
            fill.setMaskFilter(null);
        }
        public void layer(float a) { cv.saveLayerAlpha(null, Math.round(a * 255)); }
        public void endLayer() { cv.restore(); }
        public void clip(float x, float y, float w, float h, float rr) {
            cv.save();
            Path q = new Path();
            q.addRoundRect(r(x, y, w, h), rr * s, rr * s, Path.Direction.CW);
            cv.clipPath(q);
        }
        public void unclip() { cv.restore(); }
        public void image(int which, float x, float y, float w, float h, float rr) {
            Bitmap b = which == IMG_MARK ? mark : icon;
            if (b == null) return;
            fill.setShader(null); fill.setMaskFilter(null); fill.setColor(0xFFFFFFFF);
            if (rr > 0) clip(x, y, w, h, rr);
            cv.drawBitmap(b, null, r(x, y, w, h), fill);
            if (rr > 0) unclip();
        }
        private Paint tp(int font, float size) {
            txt.setTypeface(faces[font]);
            txt.setTextSize(size * s);
            return txt;
        }
        public float measure(String t, int font, float size) { return t == null ? 0 : tp(font, size).measureText(t) / s; }
        public float ascent(int font, float size) { return -tp(font, size).getFontMetrics().ascent / s; }
        public float descent(int font, float size) { return tp(font, size).getFontMetrics().descent / s; }
        public void text(String t, float x, float baseline, int font, float size, int argb) {
            if (t == null || t.isEmpty()) return;
            Paint p = tp(font, size);
            p.setColor(argb);
            cv.drawText(t, x * s, baseline * s, p);
        }
    }
}
