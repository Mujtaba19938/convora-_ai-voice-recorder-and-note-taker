"""Makes the generated iOS project Convora's.

The repo holds only the Dart code; CI runs `flutter create --platforms ios`
and then this script, as it does for Android. It patches:
- Info.plist: the app's name, the reasons iOS shows when it asks for the
  microphone, Face ID, photos, camera and music library, and portrait-only
  on iPhone;
- the minimum iOS version, in the Xcode project and the Podfile;
- the Podfile's permission_handler switches, so the microphone request isn't
  compiled out (it answers "denied" without them);
- the app icon, from tool/ios_icon/AppIcon-1024.png.

Run it after `flutter build ios --config-only`, which writes the Podfile; on a
project without one (Swift Package Manager only) the Podfile step is skipped.

Usage: python3 tool/ios_setup.py ios
"""
import json
import os
import plistlib
import re
import shutil
import sys

ios = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
MIN_IOS = '16.0'

# --- Info.plist ---------------------------------------------------------------

plist_path = os.path.join(ios, 'Runner', 'Info.plist')
with open(plist_path, 'rb') as f:
    info = plistlib.load(f)

info['CFBundleDisplayName'] = 'Convora'
info['CFBundleName'] = 'Convora'
info['NSMicrophoneUsageDescription'] = (
    'Convora records your meetings, lectures and voice notes with the '
    'microphone.')
info['NSFaceIDUsageDescription'] = (
    'Convora uses Face ID to unlock the app when App lock is on.')
info['NSPhotoLibraryUsageDescription'] = (
    'Convora attaches the photos you pick to a recording.')
info['NSCameraUsageDescription'] = (
    'Convora attaches the photos you take to a recording.')
info['NSAppleMusicUsageDescription'] = (
    'Convora imports the audio files you pick, to transcribe them.')
# Portrait on iPhone, every orientation on iPad.
info['UISupportedInterfaceOrientations'] = ['UIInterfaceOrientationPortrait']
info['UIRequiresFullScreen'] = False
info['ITSAppUsesNonExemptEncryption'] = False

with open(plist_path, 'wb') as f:
    plistlib.dump(info, f)

# --- Minimum iOS version --------------------------------------------------------

pbx_path = os.path.join(ios, 'Runner.xcodeproj', 'project.pbxproj')
with open(pbx_path) as f:
    pbx = f.read()
pbx, n = re.subn(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;',
                 f'IPHONEOS_DEPLOYMENT_TARGET = {MIN_IOS};', pbx)
assert n > 0, 'no IPHONEOS_DEPLOYMENT_TARGET in the Xcode project'
with open(pbx_path, 'w') as f:
    f.write(pbx)

# --- Podfile --------------------------------------------------------------------

podfile_path = os.path.join(ios, 'Podfile')
if os.path.exists(podfile_path):
    with open(podfile_path) as f:
        pod = f.read()
    pod = re.sub(r"^#?\s*platform :ios, '[\d.]+'", f"platform :ios, '{MIN_IOS}'",
                 pod, count=1, flags=re.M)
    assert f"platform :ios, '{MIN_IOS}'" in pod, 'no platform line in Podfile'
    hook = "    flutter_additional_ios_build_settings(target)\n"
    assert pod.count(hook) == 1, 'Podfile post_install changed'
    macros = (
        hook +
        "    target.build_configurations.each do |config|\n"
        "      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = "
        f"'{MIN_IOS}'\n"
        "      config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= "
        "['$(inherited)']\n"
        "      config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] += [\n"
        "        'PERMISSION_MICROPHONE=1',\n"
        "        'PERMISSION_NOTIFICATIONS=1',\n"
        "        'PERMISSION_CAMERA=1',\n"
        "        'PERMISSION_PHOTOS=1',\n"
        "      ]\n"
        "    end\n"
    )
    pod = pod.replace(hook, macros)
    with open(podfile_path, 'w') as f:
        f.write(pod)
else:
    print('No Podfile: skipping the permission_handler switches')

# --- App icon -------------------------------------------------------------------

icon_dir = os.path.join(ios, 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
shutil.rmtree(icon_dir, ignore_errors=True)
os.makedirs(icon_dir)
shutil.copyfile(os.path.join(here, 'ios_icon', 'AppIcon-1024.png'),
                os.path.join(icon_dir, 'AppIcon-1024.png'))
with open(os.path.join(icon_dir, 'Contents.json'), 'w') as f:
    json.dump({
        'images': [{
            'filename': 'AppIcon-1024.png',
            'idiom': 'universal',
            'platform': 'ios',
            'size': '1024x1024',
        }],
        'info': {'author': 'xcode', 'version': 1},
    }, f, indent=2)

print('iOS project patched')
