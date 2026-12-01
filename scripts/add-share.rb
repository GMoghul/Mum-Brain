# v1.47.0 Adds the Share sheet extension ("Mum Brain" in the iPhone's Share menu) to the Xcode project.
# Run after add-widget.rb. Safe to run twice. Needs the App ID com.gmoghul.mumbrainsorted.share
# (with the App Group group.com.gmoghul.mumbrainsorted) on developer.apple.com.
require 'xcodeproj'

TEAM = '327WHDC3C5'
SHARE_ID = 'com.gmoghul.mumbrainsorted.share'

proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
app = proj.targets.find { |t| t.name == 'App' } or abort('App target not found')
if proj.targets.any? { |t| t.name == 'MumBrainShare' }
  puts 'Share extension already added'
  exit 0
end
app_cfg = app.build_configurations.find { |c| c.name == 'Release' } || app.build_configurations.first
version = app_cfg.build_settings['MARKETING_VERSION'] || '1.0'

x = proj.new_target(:app_extension, 'MumBrainShare', :ios, '15.0', nil, :swift)
xg = proj.main_group.new_group('MumBrainShare', 'MumBrainShare')
x.add_file_references([xg.new_reference('ShareViewController.swift')])
xg.new_reference('Info.plist')
xg.new_reference('MumBrainShare.entitlements')

x.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = SHARE_ID
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = 'MumBrainShare/Info.plist'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_ENTITLEMENTS'] = 'MumBrainShare/MumBrainShare.entitlements'
  s['DEVELOPMENT_TEAM'] = TEAM
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
  s['SKIP_INSTALL'] = 'YES'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['MARKETING_VERSION'] = version
  s['CURRENT_PROJECT_VERSION'] = app_cfg.build_settings['CURRENT_PROJECT_VERSION'] || '1'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['SWIFT_EMIT_LOC_STRINGS'] = 'NO'
end

app.add_dependency(x)
embed = app.copy_files_build_phases.find { |ph| ph.name == 'Embed Foundation Extensions' } or abort('Embed phase not found (run add-widget.rb first)')
bf = embed.add_file_reference(x.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

proj.save
puts "Share extension added (version #{version})"
