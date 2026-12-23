package com.gmoghul.mumbrainsorted;

import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Rect;
import android.net.Uri;
import android.os.Build;
import android.os.Parcelable;

import androidx.core.content.FileProvider;

import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.Text;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

// Sharing in and out of Mum Brain on Android.
//
// In (Snap & Sort): "Mum Brain" in the phone's Share menu (WhatsApp, Chrome, Gallery, screenshots...).
// Text is handed to the app as it is. A picture is read on the phone by Google's ML Kit text reader (the
// words never leave the phone); the lines are handed to the app, which finds the events, jobs and dates
// the same way as the iPhone's share card (snapPicks in index.html) and shows the tick list.
// The app collects it with WidgetBridge.takeShare().
//
// Out (Share & Invite): WidgetBridge.share() opens the phone's Share menu with the message, and for an
// event its calendar invite (.ics) attached.
final class MbShare {
    static final String PREFS = "mb_share";

    private MbShare() {}

    private static void put(Context c, JSONObject o) {
        c.getSharedPreferences(PREFS, 0).edit().putString("share", o.toString()).apply();
    }

    static String take(Context c) {
        SharedPreferences p = c.getSharedPreferences(PREFS, 0);
        String s = p.getString("share", "");
        if (s == null || s.isEmpty()) return "";
        try {
            // still reading a picture: leave it there, the app asks again in a moment
            if ("reading".equals(new JSONObject(s).optString("k"))) return s;
        } catch (Exception ignored) {
        }
        p.edit().remove("share").apply();
        return s;
    }

    static void handle(Context c, Intent i) {
        if (i == null) return;
        String a = i.getAction();
        if (!Intent.ACTION_SEND.equals(a) && !Intent.ACTION_SEND_MULTIPLE.equals(a)) return;
        String type = i.getType() == null ? "" : i.getType();
        String text = i.getStringExtra(Intent.EXTRA_TEXT);
        String subj = i.getStringExtra(Intent.EXTRA_SUBJECT);
        Uri img = null;
        try {
            if (Intent.ACTION_SEND.equals(a)) {
                Parcelable p = i.getParcelableExtra(Intent.EXTRA_STREAM);
                if (p instanceof Uri) img = (Uri) p;
            } else {
                ArrayList<Parcelable> l = i.getParcelableArrayListExtra(Intent.EXTRA_STREAM);
                if (l != null && !l.isEmpty() && l.get(0) instanceof Uri) img = (Uri) l.get(0);
            }
        } catch (Exception ignored) {
        }
        try {
            if (img != null && type.startsWith("image/")) {
                JSONObject o = new JSONObject();
                o.put("k", "reading");
                put(c, o);
                read(c, img, text == null ? "" : text);
            } else if (text != null && !text.trim().isEmpty()) {
                JSONObject o = new JSONObject();
                o.put("k", "text");
                o.put("text", text);
                o.put("subj", subj == null ? "" : subj);
                put(c, o);
            }
        } catch (Exception ignored) {
        }
    }

    // read the words in the picture, top to bottom, left to right (like the iPhone's Vision reader)
    private static void read(Context c, Uri uri, String extra) {
        final Context app = c.getApplicationContext();
        try {
            InputImage im = InputImage.fromFilePath(app, uri);
            TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS).process(im)
                    .addOnSuccessListener(t -> done(app, lines(t), extra))
                    .addOnFailureListener(e -> done(app, new ArrayList<>(), extra));
        } catch (Exception e) {
            done(app, new ArrayList<>(), extra);
        }
    }

    private static List<String> lines(Text t) {
        List<Text.Line> all = new ArrayList<>();
        for (Text.TextBlock b : t.getTextBlocks()) all.addAll(b.getLines());
        Collections.sort(all, (x, y) -> {
            Rect a = x.getBoundingBox(), b = y.getBoundingBox();
            if (a == null || b == null) return 0;
            float tol = Math.min(a.height(), b.height()) * 0.5f;
            if (Math.abs(a.centerY() - b.centerY()) > tol) return Integer.compare(a.centerY(), b.centerY());
            return Integer.compare(a.left, b.left);
        });
        List<String> out = new ArrayList<>();
        for (Text.Line l : all) out.add(l.getText());
        return out;
    }

    private static void done(Context c, List<String> lines, String extra) {
        try {
            JSONObject o = new JSONObject();
            o.put("k", "pic");
            o.put("lines", new JSONArray(lines));
            o.put("extra", extra);
            put(c, o);
        } catch (Exception ignored) {
        }
    }

    // Share & Invite: the phone's Share menu with the message, plus a file (the event's calendar invite) if given
    static void shareOut(Context c, String text, String fileText, String fileName, String mime) throws Exception {
        Intent s = new Intent(Intent.ACTION_SEND);
        s.putExtra(Intent.EXTRA_TEXT, text == null ? "" : text);
        if (fileText != null && !fileText.isEmpty()) {
            File dir = new File(c.getCacheDir(), "send");
            //noinspection ResultOfMethodCallIgnored
            dir.mkdirs();
            String n = fileName == null || fileName.isEmpty() ? "Event.ics" : fileName.replaceAll("[\\\\/:*?\"<>|]", "");
            File f = new File(dir, n);
            try (FileOutputStream w = new FileOutputStream(f)) { w.write(fileText.getBytes(StandardCharsets.UTF_8)); }
            Uri u = FileProvider.getUriForFile(c, c.getPackageName() + ".fileprovider", f);
            s.setType(mime == null || mime.isEmpty() ? "text/calendar" : mime);
            s.putExtra(Intent.EXTRA_STREAM, u);
            s.setClipData(ClipData.newRawUri(n, u));
            s.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } else {
            s.setType("text/plain");
        }
        Intent ch = Intent.createChooser(s, null);
        ch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (Build.VERSION.SDK_INT >= 24) ch.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        c.startActivity(ch);
    }
}
