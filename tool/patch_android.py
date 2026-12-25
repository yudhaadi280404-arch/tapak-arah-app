"""Adjust the android/ folder that `flutter create` generates in CI."""
import os, re, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
man_path = os.path.join(ROOT, 'android/app/src/main/AndroidManifest.xml')
m = open(man_path).read()

perms = ['INTERNET', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION', 'FOREGROUND_SERVICE',
         'FOREGROUND_SERVICE_LOCATION', 'POST_NOTIFICATIONS', 'WAKE_LOCK']
block = ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in perms
                if f'android.permission.{p}"' not in m)
m = m.replace('<application', block + '    <application', 1)
m = re.sub(r'android:label="[^"]*"', 'android:label="Tapak Arah"', m, count=1)
intents = ('        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="sms"/></intent>\n'
           '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="tel"/></intent>\n'
           '        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>\n'
           '        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="smsto"/></intent>\n')
if '<queries>' in m:
    m = m.replace('<queries>', '<queries>\n' + intents, 1)
else:
    m = m.replace('</manifest>', '    <queries>\n' + intents + '    </queries>\n</manifest>')
open(man_path, 'w').write(m)

res = os.path.join(ROOT, 'android/app/src/main/res')
icons = os.path.join(ROOT, 'tool/icons')
for d in os.listdir(icons):
    os.makedirs(os.path.join(res, d), exist_ok=True)
    for f in os.listdir(os.path.join(icons, d)):
        shutil.copy(os.path.join(icons, d, f), os.path.join(res, d, f))
os.makedirs(os.path.join(res, 'mipmap-anydpi-v26'), exist_ok=True)
open(os.path.join(res, 'mipmap-anydpi-v26/ic_launcher.xml'), 'w').write(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background"/>\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
    '</adaptive-icon>\n')
os.makedirs(os.path.join(res, 'values'), exist_ok=True)
open(os.path.join(res, 'values/ic_launcher_background.xml'), 'w').write(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    '    <color name="ic_launcher_background">#1F2937</color>\n</resources>\n')
print(open(man_path).read())
