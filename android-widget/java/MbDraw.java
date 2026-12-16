package com.gmoghul.mumbrainsorted;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.List;
import java.util.Locale;

// Lays out and draws the Android widgets as pictures, the same as the iPhone widgets
// (ios-widget/MumBrainWidget/MumBrainWidget.swift on the app-store branch). Sizes are the iPhone's points, used as dp.
// Plain Java on purpose (no Android parts), so the layout can be checked off the phone too.
final class MbDraw {

    // ---------- data (filled in by MbWidgets from the app's widget summary) ----------
    static final class Job { String id = "", t = "", tm = "", c = ""; boolean done; }
    static final class Bar { String t = "", c = ""; int s, e, r; }
    static final class Data {
        boolean has;                       // false until the app has sent anything
        String day = "";                   // today, yyyy-MM-dd
        List<Job> jobs = new ArrayList<>(); // today's jobs (up to 14, done ones included)
        int n = -1, nd = -1;               // all jobs today / done (more may exist than were sent)
        int dump, late;
        List<Bar> bars;                    // this week's events as bars (Mon = column 0)
        String ink = "", muted = "", line = "", mode = "light", font = "sfround";
    }
    // a job's tick circle on the picture, so MbWidgets can make it tappable
    static final class Tap { String id, day; float x, y, w, h; }

    // ---------- colours (palette() in the Swift) ----------
    static final int[] BANDS = {0xFFB8A3E8, 0xFF93B6EE, 0xFF9DD3CE};   // the icon's lilac, blue, teal rows
    int bg, ink, muted, line, accent;
    boolean dark;

    final MbCanvas g;
    final Data d;
    final Date now;
    final float W, H, R;
    final List<Tap> taps = new ArrayList<>();
    static final float PAD = 16;

    MbDraw(MbCanvas g, Data d, Date now, float w, float h, float radius, boolean systemDark) {
        this.g = g; this.d = d; this.now = now; W = w; H = h; R = radius;
        dark = "dark".equals(d.mode) || (!"light".equals(d.mode) && systemDark);
        if (dark) {
            bg = 0xFF131519; ink = 0xFFECEEF1; muted = 0xFF8C929B; line = 0xFF2B2F36; accent = 0xFF598CD9;
        } else {
            bg = 0xFFFFFFFF;   // plain white, like the iPhone (no theme colour behind)
            ink = hex(d.ink, 0xFF1B1E23); muted = hex(d.muted, 0xFF6E747D); line = hex(d.line, 0xFFE4E7EB);
            accent = 0xFF447DD4;   // a deeper shade of the icon's blue, in every theme
        }
    }

    static int hex(String s, int def) {
        if (s == null) return def;
        s = s.trim();
        if (s.startsWith("#")) s = s.substring(1);
        if (s.length() == 3) s = "" + s.charAt(0) + s.charAt(0) + s.charAt(1) + s.charAt(1) + s.charAt(2) + s.charAt(2);
        if (s.length() != 6) return def;
        try { return 0xFF000000 | Integer.parseInt(s, 16); } catch (Exception e) { return def; }
    }
    static int alpha(int c, double a) { return ((int) Math.round(Math.max(0, Math.min(1, a)) * 255) << 24) | (c & 0xFFFFFF); }
    static int mix(int a, int b, double k) {   // k of a, the rest b
        int r = (int) (((a >> 16) & 255) * k + ((b >> 16) & 255) * (1 - k));
        int gg = (int) (((a >> 8) & 255) * k + ((b >> 8) & 255) * (1 - k));
        int bl = (int) ((a & 255) * k + (b & 255) * (1 - k));
        return 0xFF000000 | (r << 16) | (gg << 8) | bl;
    }

    // ---------- fonts (enum F in the Swift): the phone's own font, the greeting in Newsreader italic ----------
    boolean clean() { return "clean".equals(d.font); }
    int fGreet() { return clean() ? MbCanvas.FRAUN_IT : MbCanvas.NEWS_MED_IT; }
    float sGreet(float s) { return clean() ? s : s * 1.08f; }
    int fSub() { return clean() ? MbCanvas.FRAUN_IT : MbCanvas.SYS; }
    int fBody() { return clean() ? MbCanvas.FIG_MED : MbCanvas.SYS; }
    int fBold() { return clean() ? MbCanvas.FIG_SEMI : MbCanvas.SYS_MED; }
    int fHead() { return clean() ? MbCanvas.FRAUN_SEMI : "news".equals(d.font) ? MbCanvas.NEWS_REG : MbCanvas.SYS_SEMI; }
    float sHead(float s) { return "news".equals(d.font) && !clean() ? s * 1.06f : s; }

    // ---------- text helpers ----------
    float box(int f, float s) { return g.ascent(f, s) + g.descent(f, s); }
    String cut(String s, int f, float size, float maxW) {
        if (s == null) return "";
        if (maxW <= 0) return "";
        if (g.measure(s, f, size) <= maxW) return s;
        int n = s.length();
        while (n > 0 && g.measure(s.substring(0, n).trim() + "…", f, size) > maxW) n--;
        return n == 0 ? "" : s.substring(0, n).trim() + "…";
    }
    // like SwiftUI's minimumScaleFactor: shrink to fit (down to minScale), then cut with "…"
    float shrink(String s, int f, float size, float maxW, float minScale) {
        float w = g.measure(s, f, size);
        if (w <= maxW || w == 0) return size;
        return Math.max(size * minScale, size * maxW / w);
    }
    // text with its top at y; returns the height used
    float textTop(String s, float x, float y, int f, float size, int col, float maxW) {
        g.text(cut(s, f, size, maxW), x, y + g.ascent(f, size), f, size, col);
        return box(f, size);
    }
    void textMid(String s, float x, float cy, int f, float size, int col, float maxW) {
        g.text(cut(s, f, size, maxW), x, cy + (g.ascent(f, size) - g.descent(f, size)) / 2, f, size, col);
    }
    void textCentred(String s, float cx, float y, int f, float size, int col, float maxW) {
        String c = cut(s, f, size, maxW);
        g.text(c, cx - g.measure(c, f, size) / 2, y + g.ascent(f, size), f, size, col);
    }

    // ---------- dates, said the British way ----------
    String weekday() { return new SimpleDateFormat("EEEE", Locale.UK).format(now); }
    String spokenDate() {
        Calendar c = Calendar.getInstance();
        c.setTime(now);
        int n = c.get(Calendar.DAY_OF_MONTH);
        String suf = (n % 100 >= 11 && n % 100 <= 13) ? "th" : n % 10 == 1 ? "st" : n % 10 == 2 ? "nd" : n % 10 == 3 ? "rd" : "th";
        return n + suf + " " + new SimpleDateFormat("MMMM", Locale.UK).format(now);
    }
    String greeting() {
        Calendar c = Calendar.getInstance();
        c.setTime(now);
        int h = c.get(Calendar.HOUR_OF_DAY);
        return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening";
    }

    // ---------- today's numbers (DayEntry in the Swift) ----------
    List<Job> open() { List<Job> o = new ArrayList<>(); for (Job j : d.jobs) if (!j.done) o.add(j); return o; }
    int total() { return Math.max(d.n < 0 ? 0 : d.n, d.jobs.size()); }
    int doneCount() { if (d.nd >= 0) return d.nd; int k = 0; for (Job j : d.jobs) if (j.done) k++; return k; }
    int jobsLeft() { return Math.max(0, total() - doneCount()); }
    String headline() {
        if (d.jobs.isEmpty()) return "Nothing planned";
        if (open().isEmpty()) return "All done today";
        return jobsLeft() == 1 ? "1 to do today" : jobsLeft() + " to do today";
    }
    String subline() {
        if (d.jobs.isEmpty()) return d.dump > 0 ? d.dump + " waiting in Brain dump" : "Enjoy your day";
        return doneCount() == 1 ? "1 job ticked off" : doneCount() + " jobs ticked off";
    }
    String countWords() {   // "3 jobs today" / "2 of 5 done"
        int t = total(), dn = doneCount();
        return dn == 0 ? (t == 1 ? "1 job today" : t + " jobs today") : dn + " of " + t + " done";
    }

    // ---------- pieces ----------
    void card() { g.rrect(0, 0, W, H, R, bg); }

    void brainIcon(float x, float y, float s) {
        g.image(MbCanvas.IMG_ICON, x, y, s, s, s * 0.24f);
        g.rrectStroke(x, y, s, s, s * 0.24f, 0.5f, 0x0F000000);
    }

    void tick(float cx, float cy, float size, int col, boolean done, int check) {
        if (done) {
            g.circle(cx, cy, size / 2, col);
            float s = size;
            g.polyline(new float[]{cx - s * 0.2f, cy + s * 0.01f, cx - s * 0.06f, cy + s * 0.15f, cx + s * 0.21f, cy - s * 0.15f}, Math.max(1.4f, s * 0.1f), check);
        } else {
            float lw = Math.max(1.5f, size * 0.13f);
            g.ring(cx, cy, size / 2 - lw / 2, lw, col);
        }
    }

    // one soft, slightly wavy brushstroke row (BrushRow)
    float[] brushRow(float x0, float w, float top, float h, double seed) {
        int steps = 24;
        float[] p = new float[(steps + 1) * 4];
        int k = 0;
        for (int i = 0; i <= steps; i++) {
            double x = (w + 8) * i / (double) steps - 4;
            p[k++] = x0 + (float) x;
            p[k++] = top + wob(x, 1, seed);
        }
        for (int i = steps; i >= 0; i--) {
            double x = (w + 8) * i / (double) steps - 4;
            p[k++] = x0 + (float) x;
            p[k++] = top + h + wob(x, 1.7, seed);
        }
        return p;
    }
    static float wob(double x, double k, double seed) {
        return (float) (Math.sin(x * 0.045 + seed * k) * 0.6 + Math.sin(x * 0.13 + seed * 2.1 * k) * 0.35);
    }

    // the three painted rows behind the bottom line, edge to edge (WashBand)
    void washBand(float cy) {
        float x0 = PAD - 24, w = W - 2 * PAD + 48, h = 20f / 3, top = cy - 10;
        g.clip(0, 0, W, H, R);
        g.layer(dark ? 0.35f : 0.55f);
        for (int i = 0; i < 3; i++) g.polygon(brushRow(x0, w, top + i * h, h, i * 1.9 + 0.7), BANDS[i], 0.7f);
        g.endLayer();
        g.unclip();
    }

    // the round + in the bottom right
    void addButton(float cy) {
        float cx = W - PAD - 13;
        g.circle(cx, cy, 13, accent);
        g.line(cx - 5.2f, cy, cx + 5.2f, cy, 2.1f, 0xFFFFFFFF);
        g.line(cx, cy - 5.2f, cx, cy + 5.2f, 2.1f, 0xFFFFFFFF);
    }

    // BottomLine: wash, then whoever draws the words, then the +. Returns the line's centre.
    float bottomLine() {
        float cy = H - PAD - 13;
        washBand(cy);
        addButton(cy);
        return cy;
    }

    // a job row: tick circle (tap to tick off), the job, its time on the right (Row)
    float rowHeight(float size) { return Math.max(box(fBody(), size), size + 1); }
    void row(Job j, float x, float top, float w, float size) {
        float ring = size + 1, rh = rowHeight(size), cy = top + rh / 2;
        tick(x + ring / 2, cy, ring, ink, j.done, bg);
        Tap t = new Tap();
        t.id = j.id; t.day = d.day; t.x = x - 8; t.y = cy - 15; t.w = ring + 22; t.h = 30;
        taps.add(t);
        float tx = x + ring + 7, right = x + w, tmW = 0;
        if (j.tm != null && !j.tm.isEmpty()) {
            tmW = g.measure(j.tm, fBody(), size - 2);
            textMid(j.tm, right - tmW, cy, fBody(), size - 2, muted, tmW + 1);
        }
        textMid(j.t, tx, cy, fBody(), size, j.done ? muted : ink, right - tx - (tmW > 0 ? tmW + 4 : 2));
    }

    // Message (centred): all done / nothing planned, a calm resting state in the middle of the space
    void messageCentred(float x, float y, float w, float h, float size) {
        boolean ticks = !d.jobs.isEmpty();
        float hb = box(fBold(), size), sb = box(fBody(), size - 1.5f), tk = size + 8;
        float total = (ticks ? tk + 2 + 5 : 0) + hb + 5 + sb;
        float top = y + (h - total) / 2, cx = x + w / 2;
        if (ticks) { tick(cx, top + tk / 2, tk, accent, true, 0xFFFFFFFF); top += tk + 2 + 5; }
        textCentred(headline(), cx, top, fBold(), size, ink, w);
        textCentred(subline(), cx, top + hb + 5, fBody(), size - 1.5f, muted, w);
    }
    // Message (in a list): tick + headline, the line underneath; returns the height used
    float messageLeft(float x, float y, float w, float size) {
        boolean ticks = !d.jobs.isEmpty();
        float hb = box(fBold(), size), lh = Math.max(hb, ticks ? size + 2 : 0), tx = x;
        if (ticks) { tick(x + (size + 2) / 2, y + lh / 2, size + 2, accent, true, 0xFFFFFFFF); tx += size + 2 + 6; }
        textMid(headline(), tx, y + lh / 2, fBold(), size, ink, x + w - tx);
        float sb = textTop(subline(), x, y + lh + 3, fBody(), size - 1.5f, muted, w);
        return lh + 3 + sb;
    }

    void noData(String title) {
        card();
        float y = PAD;
        y += textTop(title, PAD, y, fHead(), sHead(20), ink, W - 2 * PAD) + 4;
        // a few words, wrapped
        String[] words = "Open the app once to see your jobs here.".split(" ");
        StringBuilder ln = new StringBuilder();
        for (String wd : words) {
            String t = ln.length() == 0 ? wd : ln + " " + wd;
            if (g.measure(t, fBody(), 12) > W - 2 * PAD && ln.length() > 0) {
                y += textTop(ln.toString(), PAD, y, fBody(), 12, muted, W - 2 * PAD);
                ln = new StringBuilder(wd);
            } else ln = new StringBuilder(t);
        }
        textTop(ln.toString(), PAD, y, fBody(), 12, muted, W - 2 * PAD);
    }

    // ================= Today =================
    // small: a calm daily nudge - the icon, the day and date, and the wash and + with the job count on it (SmallView)
    void todaySmall() {
        if (!d.has) { noData("Today"); return; }
        card();
        brainIcon(PAD, PAD, 30);
        float cy = bottomLine();
        String count = total() == 0 ? "No jobs today" : jobsLeft() == 0 ? "All done"
                : doneCount() > 0 ? doneCount() + " of " + total() + " done" : (total() == 1 ? "1 job today" : total() + " jobs today");
        float cs = shrink(count, fBody(), 11, 86, 0.8f);
        textMid(count, PAD, cy, fBody(), cs, muted, 86);

        String wd = weekday(), dt = spokenDate();
        float maxW = W - 2 * PAD;
        float s1 = shrink(wd, fSub(), 17, maxW, 0.7f), s2 = shrink(dt, fSub(), 13, maxW, 0.8f);
        float block = box(fSub(), s1) + 1 + box(fSub(), s2);
        float top = PAD + 30, bottom = cy - 13;
        float y = top + Math.max(6, (bottom - top - block) / 2);
        y += textTop(wd, PAD, y, fSub(), s1, ink, maxW) + 1;
        textTop(dt, PAD, y, fSub(), s2, muted, maxW);
    }

    // medium: greeting, day and date on the left, the jobs still to do on the right (MediumView)
    void todayMedium() {
        if (!d.has) { noData("Today"); return; }
        card();
        float lw = 122, x = PAD, y = PAD;
        brainIcon(x, y, 34);
        y += 34 + 7;
        String gr = greeting() + "!";
        // the greeting may run a little past the column, as on the iPhone, rather than being cut off
        float gw = Math.min(lw + 14, W - 2 * PAD);
        float gs = shrink(gr, fGreet(), sGreet(17), gw, 0.75f);
        y += textTop(gr, x, y, fGreet(), gs, ink, gw) + 3;
        y += textTop(weekday(), x, y, fSub(), 13.5f, muted, lw);
        String dt = spokenDate();
        textTop(dt, x, y, fSub(), shrink(dt, fSub(), 13.5f, lw, 0.8f), muted, lw);

        float cy = bottomLine();
        List<Job> open = open();
        boolean resting = open.isEmpty();
        float rx = PAD + lw + 14, rw = W - PAD - rx, ry = PAD, rh = cy - 13 - 6 - PAD;
        int shown = 0;
        if (resting) {
            messageCentred(rx, ry, rw, rh, 14);
        } else {
            // up to 5 jobs, fewer if they don't fit; centred in the space above the bottom line
            float h1 = rowHeight(12);
            int count = 5;
            while (count > 3 && count * h1 + (count - 1) * 7 > rh) count--;
            shown = Math.min(count, open.size());
            float list = shown * h1 + (shown - 1) * 7, top = ry + (rh - list) / 2;
            for (int i = 0; i < shown; i++) row(open.get(i), rx, top + i * (h1 + 7), rw, 12);
        }
        if (!resting) {
            String c = countWords();
            textMid(c, PAD, cy, fBody(), 11.5f, muted, lw);
            int more = Math.max(0, jobsLeft() - shown);
            if (more > 0) textMid("+" + more + " more", PAD + lw + 14, cy, fBody(), 11.5f, muted, W - PAD - 26 - 4 - (PAD + lw + 14));
        }
    }

    // ================= Week =================
    String[] DAYS = {"MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"};

    Calendar monday() {
        Calendar c = Calendar.getInstance();
        c.setTime(now);
        c.set(Calendar.HOUR_OF_DAY, 12);
        int back = (c.get(Calendar.DAY_OF_WEEK) + 5) % 7;
        c.add(Calendar.DAY_OF_MONTH, -back);
        return c;
    }

    // the month centred, the brain mark to its left, a thin blue line, then the days with events as bars
    void week(boolean large) {
        if (!d.has) { noData("This week"); return; }
        card();
        List<Bar> bars = d.bars == null ? new ArrayList<>() : d.bars;
        float cw = W - 2 * PAD, x = PAD;
        float y = large ? PAD : PAD - 4;
        float cy = bottomLine();
        float floor = cy - 13 - (large ? 4 : 5);   // the Spacer above the wash

        // month + brain mark
        String month = new SimpleDateFormat("MMMM", Locale.UK).format(now);
        float mark = large ? 21 : 19, fh = large ? 23 : 20, ms = sGreet(large ? 19 : 17);
        float mw = g.measure(month, fGreet(), ms), mx = x + (cw - mw) / 2;
        textMid(month, mx, y + fh / 2, fGreet(), ms, ink, cw);
        g.image(MbCanvas.IMG_MARK, mx - mark - 6, y + (fh - mark) / 2, mark, mark, 0);
        y += fh + 3;
        g.rect(x + 2, y, cw - 4, 1, alpha(0xA9C6F2, 0.6));
        y += 1 + 3;

        // day heads
        float sp = 3, colW = (cw - sp * 6) / 7;
        Calendar c = monday();
        int todayCol = -1;
        String today = d.day;
        SimpleDateFormat ymd = new SimpleDateFormat("yyyy-MM-dd", Locale.UK);
        float headTop = y;
        for (int i = 0; i < 7; i++) {
            float cx = x + i * (colW + sp) + colW / 2;
            textCentred(DAYS[i], cx, headTop, MbCanvas.SYS_MED, 8, muted, colW + sp);
            float dy = headTop + box(MbCanvas.SYS_MED, 8) + 2;
            boolean isToday = ymd.format(c.getTime()).equals(today);
            if (isToday) { g.circle(cx, dy + 8.5f, 8.5f, accent); todayCol = i; }
            String num = String.valueOf(c.get(Calendar.DAY_OF_MONTH));
            textMid(num, cx - g.measure(num, MbCanvas.SYS_MED, 10.5f) / 2, dy + 8.5f, MbCanvas.SYS_MED, 10.5f, isToday ? 0xFFFFFFFF : ink, colW + sp);
            c.add(Calendar.DAY_OF_MONTH, 1);
        }
        y = headTop + box(MbCanvas.SYS_MED, 8) + 2 + 17 + 1 + 2;

        // how many rows of events: large keeps room for today's jobs underneath (WeekView's ViewThatFits)
        int maxR = -1;
        for (Bar b : bars) maxR = Math.max(maxR, b.r);
        int left = jobsLeft();
        float rowH = 11.5f, gap = 2;
        // medium: 3 rows of events, or more (up to 7) when the widget is stretched taller
        int fitRows = (int) Math.floor((floor - y - 12) / (rowH + gap));
        int pills = large ? (left > 0 ? 6 : 7) : Math.max(3, Math.min(7, fitRows));

        if (large && left > 0) {
            // fewest event rows given up first: try 6 rows of events with 6..1 jobs, then 5 rows with 1 job
            float listH6 = 0;
            int limit = 6;
            for (; limit >= 1; limit--) {
                float calH = calHeight(bars, 6, rowH, gap);
                if (y + calH + todayBlockHeight(limit) <= floor) break;
            }
            if (limit < 1) { pills = 5; limit = 1; }
            float calH = calHeight(bars, pills, rowH, gap);
            drawBars(bars, pills, x, y, colW, sp, rowH, gap);
            todayBlock(x, y + calH, cw, limit);
        } else {
            float calH = calHeight(bars, pills, rowH, gap);
            drawBars(bars, pills, x, y, colW, sp, rowH, gap);
            if (large) todayBlock(x, y + calH, cw, 4);
        }

        // bottom line words
        if (large) {
            if (total() > 0) textMid(countWords(), PAD, cy, fBody(), 11, muted, 122);
        } else {
            int n = bars.size();
            String w = n == 0 ? "No events this week" : n == 1 ? "1 event this week" : n + " events this week";
            textMid(w, PAD, cy, fBody(), 11, muted, W - 2 * PAD - 30);
        }
    }

    float calHeight(List<Bar> bars, int maxPills, float rowH, float gap) {
        int maxR = -1;
        boolean more = false;
        for (Bar b : bars) { maxR = Math.max(maxR, b.r); if (b.r >= maxPills) more = true; }
        int rows = Math.min(maxPills, maxR + 1);
        return rows * (rowH + gap) + (more ? 12 : 0);
    }

    // WeekLaneCalendar: each event once, as wide as the days it covers; any more as "+N" under the column
    void drawBars(List<Bar> bars, int maxPills, float x, float y, float colW, float sp, float rowH, float gap) {
        int maxR = -1;
        int[] over = new int[7];
        for (Bar b : bars) {
            maxR = Math.max(maxR, b.r);
            if (b.r >= maxPills) for (int c = Math.max(0, b.s); c <= Math.min(6, b.e); c++) over[c]++;
        }
        int rows = Math.min(maxPills, maxR + 1);
        int inkHex = dark ? 0xFFECEEF1 : 0xFF23201C;
        for (Bar b : bars) {
            if (b.r >= maxPills) continue;
            int s = Math.max(0, b.s), e = Math.min(6, b.e);
            float bx = x + s * (colW + sp), bw = (e - s + 1) * colW + (e - s) * sp, by = y + b.r * (rowH + gap);
            int col = hex(b.c, 0xFF9483DB);
            g.rrectGrad(bx, by, bw, rowH, 3.5f, new int[]{alpha(col, dark ? 0.55 : 0.46), alpha(col, dark ? 0.40 : 0.32), alpha(col, dark ? 0.48 : 0.40)});
            g.rrectStroke(bx, by, bw, rowH, 3.5f, 0.75f, alpha(col, 0.85));
            g.clip(bx, by, bw, rowH, 3.5f);
            // the name sits on top and is cut off at the bar's edge (no "…", like TimeTree)
            g.text(b.t, bx + 2.5f, by + rowH / 2 + (g.ascent(MbCanvas.SYS_SEMI, 8.5f) - g.descent(MbCanvas.SYS_SEMI, 8.5f)) / 2,
                    MbCanvas.SYS_SEMI, 8.5f, mix(col, inkHex, 0.58));
            g.unclip();
        }
        for (int c = 0; c < 7; c++) if (over[c] > 0) {
            textCentred("+" + over[c], x + c * (colW + sp) + colW / 2, y + rows * (rowH + gap), MbCanvas.SYS_MED, 8.5f, ink, colW + sp);
        }
    }

    // Large Week: a fine line, "Today 14th December", then today's jobs still to do (or the resting message)
    float todayBlockHeight(int limit) {
        float h = 12 + 0.5f + 10 + box(MbCanvas.SYS_SEMI, 14) + 8;
        int left = jobsLeft();
        int shown = left <= limit ? Math.min(left, open().size()) : limit - 1;
        float rh = rowHeight(13);
        h += shown * rh + Math.max(0, shown - 1) * 7;
        if (left > shown) h += (shown > 0 ? 7 : 0) + box(fBody(), 11.5f);
        return h;
    }

    void todayBlock(float x, float y, float w, int limit) {
        y += 12;
        g.rect(x, y, w, 0.5f, line);
        y += 0.5f + 10;
        float base = y + g.ascent(MbCanvas.SYS_SEMI, 14);
        g.text("Today", x, base, MbCanvas.SYS_SEMI, 14, ink);
        float tw = g.measure("Today", MbCanvas.SYS_SEMI, 14);
        g.text(cut(spokenDate(), fBody(), 12, w - tw - 6), x + tw + 6, base, fBody(), 12, muted);
        y += box(MbCanvas.SYS_SEMI, 14) + 8;
        if (jobsLeft() == 0) { messageLeft(x, y, w, 14); return; }
        List<Job> items = open();
        int left = jobsLeft();
        int shown = left <= limit ? items.size() : Math.min(items.size(), Math.max(0, limit - 1));
        float rh = rowHeight(13);
        for (int i = 0; i < shown; i++) { row(items.get(i), x, y, w, 13); y += rh + 7; }
        if (left > shown) textTop("+" + (left - shown) + " more", x, y, fBody(), 11.5f, muted, w);
    }
}
