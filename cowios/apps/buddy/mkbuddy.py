# CowiOS first-boot Setup (purplebuddy): writes the plists that make iOS Setup run once, with the Apple
# account / iCloud / Siri / Apple Pay / Screen Time / analytics / migration / Face ID panes skipped through the
# standard Cloud Configuration SkipSetup list (no MDM server, not supervised).
# Usage: mkbuddy.py OUTDIR  -> purplebuddy.plist, CloudConfigurationDetails.plist
import plistlib, sys, os
out = sys.argv[1]
SKIP = [
    'AppleID', 'iCloudStorage', 'iCloudDiagnostics', 'Siri', 'ScreenTime', 'Payment', 'Diagnostics', 'Privacy',
    'Restore', 'RestoreCompleted', 'Android', 'DeviceToDeviceMigration', 'TapToSetup', 'WatchMigration',
    'Biometric', 'TOS', 'iMessageAndFaceTime', 'MessagingActivationUsingPhoneNumber', 'SIMSetup',
    'SoftwareUpdate', 'UpdateCompleted', 'ExpressLanguage', 'Safety', 'EnableLockdownMode', 'TermsOfAddress',
    'AppStore', 'Zoom', 'DisplayTone', 'Keyboard', 'Wallpaper', 'OnBoarding', 'CameraButton', 'ActionButton',
    'Intelligence', 'Avatar',
]
cc = {
    'AllowPairing': True, 'CloudConfigurationUIComplete': True, 'ConfigurationWasApplied': True,
    'IsMandatory': False, 'IsMDMUnremovable': False, 'IsMultiUser': False, 'IsSupervised': False,
    'PostSetupProfileWasInstalled': True, 'SkipSetup': SKIP,
}
plistlib.dump(cc, open(os.path.join(out, 'CloudConfigurationDetails.plist'), 'wb'), fmt=plistlib.FMT_XML)
plistlib.dump({'SetupDone': False, 'SetupFinishedAllSteps': False},
              open(os.path.join(out, 'com.apple.purplebuddy.plist'), 'wb'), fmt=plistlib.FMT_BINARY)
