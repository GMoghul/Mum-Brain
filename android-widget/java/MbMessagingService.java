package com.gmoghul.mumbrainsorted;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.util.Base64;
import androidx.core.app.NotificationCompat;
import com.capacitorjs.plugins.pushnotifications.MessagingService;
import com.google.firebase.messaging.RemoteMessage;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import org.json.JSONObject;

// Android side of shared-list notifications (the iPhone one is ios-widget/MumBrainNotify).
// Changes arrive scrambled, so the server never sees what changed. This unscrambles them on the phone
// with the family key (handed over by the app through WidgetBridge.setNotify) and shows the job,
// who changed it and how. If anything goes wrong, a plain "something changed" notification shows instead.
// It extends Capacitor's own receiver so the app still gets new phone addresses (tokens).
public class MbMessagingService extends MessagingService {
    static final String CH_SOUND = "mb_shared";
    static final String CH_QUIET = "mb_shared_quiet";

    @Override
    public void onMessageReceived(RemoteMessage msg) {
        Map<String, String> d = msg.getData();
        if (d.containsKey("ct")) {
            show(this, d.get("iv"), d.get("ct"), "1".equals(d.get("q")));
        }
        super.onMessageReceived(msg); // lets the app react too if it's open
    }

    static void channels(Context c) {
        if (Build.VERSION.SDK_INT < 26) return;
        NotificationManager nm = c.getSystemService(NotificationManager.class);
        NotificationChannel s = new NotificationChannel(CH_SOUND, "Shared list", NotificationManager.IMPORTANCE_HIGH);
        s.setDescription("When your family adds, changes or ticks off a shared job");
        NotificationChannel q = new NotificationChannel(CH_QUIET, "Shared list (quiet)", NotificationManager.IMPORTANCE_LOW);
        q.setDescription("Shared list changes, with no sound or pop-up");
        nm.createNotificationChannel(s);
        nm.createNotificationChannel(q);
    }

    static void show(Context c, String iv, String ct, boolean quiet) {
        String title = "Shared list", sub = "", body = "A shared job has changed. Open the app to see what’s new.";
        try {
            JSONObject n = unscramble(c, iv, ct);
            if (n != null) {
                if (!n.optString("t").isEmpty()) title = n.optString("t");
                sub = n.optString("s");
                if (!n.optString("b").isEmpty()) body = n.optString("b");
            }
        } catch (Exception e) { /* plain text below */ }

        channels(c);
        Intent open = new Intent(Intent.ACTION_VIEW, Uri.parse("mumbrain://shared"), c, MainActivity.class);
        open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent pi = PendingIntent.getActivity(c, 7, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);

        String text = sub.isEmpty() ? body : sub;
        String big = sub.isEmpty() ? body : sub + "\n" + body;
        NotificationCompat.Builder b = new NotificationCompat.Builder(c, quiet ? CH_QUIET : CH_SOUND)
            .setSmallIcon(R.drawable.ic_stat_mb)
            .setColor(0xFF3767AE)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(new NotificationCompat.BigTextStyle().bigText(big))
            .setGroup("shared")
            .setAutoCancel(true)
            .setContentIntent(pi)
            .setPriority(quiet ? NotificationCompat.PRIORITY_LOW : NotificationCompat.PRIORITY_HIGH);
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        nm.notify((int) (System.currentTimeMillis() & 0x7fffffff), b.build());
    }

    static JSONObject unscramble(Context c, String ivS, String ctS) throws Exception {
        String keyS = c.getSharedPreferences(MbWidgets.PREFS, 0).getString("notifyKey", "");
        if (keyS.isEmpty() || ivS == null || ctS == null) return null;
        byte[] key = Base64.decode(keyS, Base64.DEFAULT);
        if (key.length != 32) return null;
        byte[] iv = Base64.decode(ivS, Base64.DEFAULT);
        byte[] ct = Base64.decode(ctS, Base64.DEFAULT); // Web Crypto puts the 16-byte check tag on the end, as Java expects
        Cipher ci = Cipher.getInstance("AES/GCM/NoPadding");
        ci.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key, "AES"), new GCMParameterSpec(128, iv));
        ci.updateAAD("mb-note".getBytes(StandardCharsets.UTF_8));
        return new JSONObject(new String(ci.doFinal(ct), StandardCharsets.UTF_8));
    }
}
