#!/bin/bash
# Run on GitHub's Mac after `npx cap sync ios`: copies the widget files in and wires them up.
set -euo pipefail
cp -R ios-widget/MumBrainWidget ios/App/MumBrainWidget
cp -R ios-widget/MumBrainNotify ios/App/MumBrainNotify
cp -R ios-widget/MumBrainShare ios/App/MumBrainShare
cp ios-widget/App/*.swift ios-widget/App/App.entitlements ios/App/App/

# Main screen uses MainViewController (registers the widget bridge plugin)
SB=ios/App/App/Base.lproj/Main.storyboard
sed -i '' 's/customClass="CAPBridgeViewController" customModule="Capacitor"/customClass="MainViewController" customModule="App" customModuleProvider="target"/' "$SB"
grep -q 'customClass="MainViewController"' "$SB" || { echo "::error::Couldn't switch the main screen to MainViewController"; grep -n customClass "$SB"; exit 1; }

# mumbrain:// links, so tapping the widget opens Today
PLIST=ios/App/App/Info.plist
/usr/libexec/PlistBuddy -c "Delete :CFBundleURLTypes" "$PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes array" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes:0 dict" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes:0:CFBundleURLName string com.gmoghul.mumbrainsorted" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string mumbrain" "$PLIST"

# v1.81.4: INAlternativeAppNames removed - Apple's processing rejected builds 295-297 that had it
/usr/libexec/PlistBuddy -c "Delete :INAlternativeAppNames" "$PLIST" 2>/dev/null || true

# v1.82.0 Reminders inbox: why the app asks to see Reminders (Siri's "remind me to…" lands in the app's own list)
RMSG="So jobs you add with Siri (“Hey Siri, remind me to…”) can move from your Mum Brain list in Reminders into your Brain dump."
for K in NSRemindersFullAccessUsageDescription NSRemindersUsageDescription; do
  /usr/libexec/PlistBuddy -c "Delete :$K" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$K string '$RMSG'" "$PLIST"
done

# v1.87.0 Calendar peek: why the app asks to see Calendars (read only, shown next to Mum Brain's own events)
CMSG="So you can see your iPhone calendar next to your jobs and plan around it. Mum Brain only reads it and never changes it."
for K in NSCalendarsFullAccessUsageDescription NSCalendarsUsageDescription; do
  /usr/libexec/PlistBuddy -c "Delete :$K" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :$K string '$CMSG'" "$PLIST"
done

ruby -e "require 'xcodeproj'" 2>/dev/null || sudo gem install xcodeproj --no-document
ruby scripts/add-widget.rb
ruby scripts/add-notify.rb
# v1.47.0 Share sheet. Switched on once the App ID com.gmoghul.mumbrainsorted.share exists on
# developer.apple.com (with the App Group); until then the build leaves it out.
if [ -f ios-widget/MumBrainShare/ENABLED ]; then ruby scripts/add-share.rb; else echo "Share extension not switched on yet (no ios-widget/MumBrainShare/ENABLED)"; fi
