# Apply the CowiOS first-boot Setup to an iOS root tree (installer image), after upstream sweet-root-tweaks.py:
# undoes its SetupDone skip so iOS Setup runs once on first boot, and installs the SkipSetup list (mkbuddy.py).
# Usage: apply-root.py ROOT   (ROOT = mounted root filesystem, e.g. /mnt/ios-root)
import os, plistlib, shutil, subprocess, sys, tempfile
root = sys.argv[1]
here = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
subprocess.check_call([sys.executable, os.path.join(here, 'mkbuddy.py'), tmp])
prefs = os.path.join(root, 'private/var/mobile/Library/Preferences')
cp = os.path.join(root, 'private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/'
                  'Library/ConfigurationProfiles')
os.makedirs(cp, exist_ok=True)
pb = os.path.join(prefs, 'com.apple.purplebuddy.plist')
d = plistlib.load(open(pb, 'rb')) if os.path.exists(pb) else {}
for k in ('SetupDone', 'SetupFinishedAllSteps'):
    d[k] = False
plistlib.dump(d, open(pb, 'wb'), fmt=plistlib.FMT_BINARY)
os.chown(pb, 501, 501); os.chmod(pb, 0o600)
dst = os.path.join(cp, 'CloudConfigurationDetails.plist')
shutil.copyfile(os.path.join(tmp, 'CloudConfigurationDetails.plist'), dst)
os.chown(dst, 501, -2); os.chmod(dst, 0o644)
print('first-boot Setup enabled in', root)
