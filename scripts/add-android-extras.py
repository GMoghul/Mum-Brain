# Adds Android-only extras to the generated Android project (run on GitHub after "npx cap sync android"):
#  1. App shortcuts: hold the app icon for "Add a job", "Brain dump", "Today" and "This week".
#  2. A Quick Settings button ("Add a job") for the swipe-down panel.
#  3. Home-screen widgets (Today and This week), from the files in android-widget/.
#  4. mumbrain:// links, so both of the above open the right page (handled by openLink() in index.html).
#  5. Shared-list notifications: the Firebase file (android-widget/google-services.json), the notification
#     icon, and MbMessagingService, which unscrambles each change on the phone (in place of Capacitor's own receiver).
# The android/ folder is made fresh on every build, so all of this is written in here, not saved in the repo.
import os, shutil

PKG = 'com.gmoghul.mumbrainsorted'
root = os.path.join(os.path.dirname(__file__), '..', 'android', 'app', 'src', 'main')
res = os.path.join(root, 'res')

def write(rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, 'w', encoding='utf-8').write(text.strip() + '\n')

# ---------- words ----------
write('res/values/mb_extras.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="mb_add">Add a job</string>
    <string name="mb_dump">Brain dump</string>
    <string name="mb_today">Today</string>
    <string name="mb_week">This week</string>
    <string name="mb_w_today">Today</string>
    <string name="mb_w_today_desc">Today’s jobs at a glance, with a soft painted wash. Stretch it wider to see the jobs listed.</string>
    <string name="mb_w_week">Week and today</string>
    <string name="mb_w_week_desc">Your week’s events, Monday to Sunday, with today’s jobs underneath.</string>
    <string name="mb_w_weekcal">Week</string>
    <string name="mb_w_weekcal_desc">Your week’s events at a glance, Monday to Sunday, as a calendar.</string>
</resources>
''')

# ---------- shortcut icons: soft lilac circle with a blue symbol, like the app ----------
GLYPHS = {
    'add': 'M19,13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z',
    'dump': 'M3,13h2v-2H3v2zM3,17h2v-2H3v2zM3,9h2V7H3v2zM7,13h14v-2H7v2zM7,17h14v-2H7v2zM7,7v2h14V7H7z',
    'today': 'M19,4h-1V2h-2v2H8V2H6v2H5C3.89,4 3,4.9 3,6v14c0,1.1 0.89,2 2,2h14c1.1,0 2,-0.9 2,-2V6C21,4.9 20.1,4 19,4zM19,20H5V9h14V20zM7,11h5v5H7z',
    'week': 'M6,5H3C2.45,5 2,5.45 2,6v12c0,0.55 0.45,1 1,1h3c0.55,0 1,-0.45 1,-1V6C7,5.45 6.55,5 6,5zM20,5h-3c-0.55,0 -1,0.45 -1,1v12c0,0.55 0.45,1 1,1h3c0.55,0 1,-0.45 1,-1V6C21,5.45 20.55,5 20,5zM13,5h-3C9.45,5 9,5.45 9,6v12c0,0.55 0.45,1 1,1h3c0.55,0 1,-0.45 1,-1V6C14,5.45 13.55,5 13,5z',
}
for name, path in GLYPHS.items():
    write('res/drawable/mb_sc_%s.xml' % name, '''
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="48dp" android:height="48dp" android:viewportWidth="48" android:viewportHeight="48">
    <path android:fillColor="#ECE8F8" android:pathData="M24,0A24,24 0,1 1,24 48A24,24 0,1 1,24 0Z"/>
    <group android:translateX="12" android:translateY="12">
        <path android:fillColor="#3767AE" android:pathData="%s"/>
    </group>
</vector>
''' % path)

# Quick Settings icon: plain white (the phone colours it to match its own panel)
write('res/drawable/mb_tile_add.xml', '''
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M14,10H3v2h11v-2zM14,6H3v2h11V6zM18,14v-4h-2v4h-4v2h4v4h2v-4h4v-2h-4zM3,16h7v-2H3v2z"/>
</vector>
''')

# ---------- app shortcuts ----------
def sc(sid, icon, label, link):
    return '''
    <shortcut android:shortcutId="%s" android:enabled="true" android:icon="@drawable/mb_sc_%s"
        android:shortcutShortLabel="@string/%s" android:shortcutLongLabel="@string/%s">
        <intent android:action="android.intent.action.VIEW" android:data="%s"
            android:targetPackage="%s" android:targetClass="%s.MainActivity"/>
    </shortcut>''' % (sid, icon, label, label, link, PKG, PKG)

write('res/xml/mb_shortcuts.xml', '<?xml version="1.0" encoding="utf-8"?>\n<shortcuts xmlns:android="http://schemas.android.com/apk/res/android">'
      + sc('add', 'add', 'mb_add', 'mumbrain://add')
      + sc('dump', 'dump', 'mb_dump', 'mumbrain://dump')
      + sc('today', 'today', 'mb_today', 'mumbrain://today')
      + sc('week', 'week', 'mb_week', 'mumbrain://week')
      + '\n</shortcuts>')

# ---------- Quick Settings button ----------
write('java/' + PKG.replace('.', '/') + '/AddJobTileService.java', '''
package %s;

import android.app.PendingIntent;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

// The "Add a job" button in the swipe-down Quick Settings panel: opens Mum Brain with the add box ready.
public class AddJobTileService extends TileService {
    @Override
    public void onStartListening() {
        Tile t = getQsTile();
        if (t == null) return;
        t.setState(Tile.STATE_INACTIVE);
        t.setLabel(getString(R.string.mb_add));
        if (Build.VERSION.SDK_INT >= 29) t.setSubtitle(getString(R.string.app_name));
        t.updateTile();
    }

    @Override
    public void onClick() {
        if (isLocked()) unlockAndRun(this::openAdd); else openAdd();
    }

    @SuppressWarnings("deprecation")
    private void openAdd() {
        Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse("mumbrain://add"), this, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, i,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        } else {
            startActivityAndCollapse(i);
        }
    }
}
''' % PKG)

# ---------- home-screen widgets: copy in android-widget/ (Java code, layouts, pictures) ----------
wsrc = os.path.join(os.path.dirname(__file__), '..', 'android-widget')
jdst = os.path.join(root, 'java', *PKG.split('.'))
for f in os.listdir(os.path.join(wsrc, 'java')):
    shutil.copy(os.path.join(wsrc, 'java', f), os.path.join(jdst, f))   # includes MainActivity (adds the widget plugin)
for dirpath, _, files in os.walk(os.path.join(wsrc, 'res')):
    rel = os.path.relpath(dirpath, os.path.join(wsrc, 'res'))
    os.makedirs(os.path.join(res, rel), exist_ok=True)
    for f in files:
        shutil.copy(os.path.join(dirpath, f), os.path.join(res, rel, f))

# ---------- notifications: small white icon (Android shows it in the status bar) + Firebase file ----------
write('res/drawable/ic_stat_mb.xml', '''
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
    <path android:fillColor="#FFFFFFFF" android:pathData="M5,3h14a3,3 0,0 1,3 3v9a3,3 0,0 1,-3 3h-7l-5,4v-4H5a3,3 0,0 1,-3 -3V6a3,3 0,0 1,3 -3zM7,7.25v1.5h10v-1.5zM7,10.25v1.5h10v-1.5zM7,13.25v1.5h6v-1.5z"/>
</vector>
''')
shutil.copy(os.path.join(wsrc, 'google-services.json'),
            os.path.join(os.path.dirname(__file__), '..', 'android', 'app', 'google-services.json'))
# MbMessagingService builds on Firebase Messaging, which Capacitor's plugin keeps to itself, so add it to the app too
bg = os.path.join(os.path.dirname(__file__), '..', 'android', 'app', 'build.gradle')
g = open(bg, encoding='utf-8').read()
# Same test key for every build, so a new test app installs over the old one (Android refuses an update signed
# with a different key). Test builds only: the Play Store version will have its own private key.
if 'mb-test-signing' not in g:
    g += '''
// mb-test-signing
android {
    signingConfigs {
        debug {
            storeFile file('../../android-widget/test-signing.keystore')
            storePassword 'android'
            keyAlias 'androiddebugkey'
            keyPassword 'android'
        }
    }
    buildTypes { debug { signingConfig signingConfigs.debug } }
}
'''
if 'mb-firebase-messaging' not in g:
    g += '''
// mb-firebase-messaging: for MbMessagingService (shared-list notifications)
dependencies {
    implementation "com.google.firebase:firebase-messaging:${project.hasProperty('firebaseMessagingVersion') ? rootProject.ext.firebaseMessagingVersion : '24.1.0'}"
}
'''
    open(bg, 'w', encoding='utf-8').write(g)
# mb-mlkit: Snap & Sort reads the words in a shared picture on the phone (Google's ML Kit text reader, built in,
# nothing uploaded)
g = open(bg, encoding='utf-8').read()
if 'mb-mlkit' not in g:
    g += '''
// mb-mlkit: Snap & Sort's on-phone text reader
dependencies {
    implementation 'com.google.mlkit:text-recognition:16.0.1'
}
'''
    open(bg, 'w', encoding='utf-8').write(g)

# ---------- manifest ----------
mp = os.path.join(root, 'AndroidManifest.xml')
m = open(mp, encoding='utf-8').read()
# Keyboard: like the iPhone app, the page doesn't shrink when the keyboard opens; the app lifts the add bar itself
# (Android shrinking the page as well sent the add bar right up to the top of the screen).
import re
if 'windowSoftInputMode' in m:
    m = re.sub(r'android:windowSoftInputMode="[^"]*"', 'android:windowSoftInputMode="adjustNothing"', m)
else:
    m = re.sub(r'(<activity\b[^>]*?android:name="[^"]*MainActivity")', r'\1\n            android:windowSoftInputMode="adjustNothing"', m, count=1)
assert 'adjustNothing' in m
if 'mb_shortcuts' not in m:
    act = '''
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="mumbrain" />
            </intent-filter>
            <meta-data android:name="android.app.shortcuts" android:resource="@xml/mb_shortcuts" />
        </activity>'''
    assert m.count('</activity>') == 1, 'expected one activity'
    m = m.replace('</activity>', act.lstrip('\n'), 1)
    svc = '''
        <service android:name=".AddJobTileService" android:exported="true"
            android:label="@string/mb_add" android:icon="@drawable/mb_tile_add"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>
        <receiver android:name=".TodayWidget" android:exported="false" android:label="@string/mb_w_today">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/mb_today_info" />
        </receiver>
        <receiver android:name=".WeekCalWidget" android:exported="false" android:label="@string/mb_w_weekcal">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/mb_weekcal_info" />
        </receiver>
        <receiver android:name=".WeekWidget" android:exported="false" android:label="@string/mb_w_week">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/mb_week_info" />
        </receiver>
        <service android:name=".MbMessagingService" android:exported="false">
            <intent-filter>
                <action android:name="com.google.firebase.MESSAGING_EVENT" />
            </intent-filter>
        </service>
        <service android:name="com.capacitorjs.plugins.pushnotifications.MessagingService" tools:node="remove" />
        <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_mb" />
    </application>'''
    assert m.count('</application>') == 1
    m = m.replace('</application>', svc.lstrip('\n'), 1)
    if 'xmlns:tools' not in m:  # needed to switch off Capacitor's own notification receiver
        m = m.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
    open(mp, 'w', encoding='utf-8').write(m)
# mb-share-in: "Mum Brain" in the Share menu for text and pictures (Snap & Sort); reading the phone's calendars
m = open(mp, encoding='utf-8').read()
if 'mb-share-in' not in m:
    share = '''
            <!-- mb-share-in: Snap & Sort -->
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="image/*" />
            </intent-filter>
        </activity>'''
    assert m.count('</activity>') == 1
    m = m.replace('</activity>', share.lstrip('\n'), 1)
    if 'android.permission.READ_CALENDAR' not in m:
        m = m.replace('<application', '<uses-permission android:name="android.permission.READ_CALENDAR" />\n    <application', 1)
    open(mp, 'w', encoding='utf-8').write(m)
# Share & Invite saves the calendar invite in the app's cache folder; Capacitor's file provider must be able to hand it on
fp = os.path.join(root, 'res', 'xml', 'file_paths.xml')
m = open(mp, encoding='utf-8').read()
if 'FileProvider' not in m:
    m = m.replace('</application>', '''    <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.fileprovider"
            android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/file_paths" />
        </provider>
    </application>''', 1)
    open(mp, 'w', encoding='utf-8').write(m)
os.makedirs(os.path.dirname(fp), exist_ok=True)
x = open(fp, encoding='utf-8').read() if os.path.exists(fp) else ''
if 'cache-path' not in x:
    open(fp, 'w', encoding='utf-8').write('''<?xml version="1.0" encoding="utf-8"?>
<paths xmlns:android="http://schemas.android.com/apk/res/android">
    <external-path name="my_images" path="." />
    <cache-path name="my_cache_images" path="." />
</paths>
''')
print(open(mp, encoding='utf-8').read())
