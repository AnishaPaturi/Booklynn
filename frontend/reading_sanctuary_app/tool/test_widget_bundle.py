"""Cross-platform source checks and negative bundle fixtures. No Xcode needed."""
import plistlib
import re
import unittest
from pathlib import Path
from xml.etree import ElementTree

from verify_widget_bundle import GROUP, GROUPS, verify, check_profiles

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "ios"
WIDGETS = IOS / "BooklynnWidgets"
ANDROID = ROOT / "android/app/src/main"


class WidgetContract(unittest.TestCase):
    def test_personal_team_profiles(self):
        from datetime import datetime, timedelta, timezone
        now = datetime.now(timezone.utc)
        files = {}
        for prefix, bundle in [("", "app"), ("widget/", "app.widget")]:
            files[prefix + "Info.plist"] = plistlib.dumps({"CFBundleIdentifier": bundle})
            files[prefix + "embedded.mobileprovision"] = {
                "CreationDate": now - timedelta(hours=1),
                "ExpirationDate": now + timedelta(days=6),
                "ProvisionedDevices": ["phone"], "TeamIdentifier": ["A"],
                "ApplicationIdentifierPrefix": ["A"],
                "Entitlements": {GROUPS: [GROUP], "application-identifier": "A." + bundle,
                                 "com.apple.developer.team-identifier": "A"}}

        def check():
            check_profiles("", "widget/", set(files), files.get, lambda data: data)

        check()
        path = "widget/embedded.mobileprovision"
        original = files[path]
        grants = original["Entitlements"]
        for change in [{"ProvisionedDevices": ["other"]},
                       {"ExpirationDate": now - timedelta(minutes=1)},
                       {"Entitlements": {**grants, GROUPS: ["group.other"]}},
                       {"Entitlements": {**grants, "application-identifier": "A.other"}},
                       {"TeamIdentifier": ["B"], "Entitlements": {
                           **grants, "com.apple.developer.team-identifier": "B"}}]:
            files[path] = {**original, **change}
            with self.assertRaises(SystemExit):
                check()
        del files[path]
        with self.assertRaises(SystemExit):
            check()

    def test_app_group_and_targets(self):
        for path in (IOS / "Runner/Runner.entitlements", WIDGETS / "BooklynnWidgets.entitlements"):
            self.assertEqual(plistlib.loads(path.read_bytes())[GROUPS], [GROUP])
        for path in (WIDGETS / "BooklynnWidgetIntents.swift",
                     ROOT / "lib/core/services/ios_widget_service.dart"):
            self.assertIn(GROUP, path.read_text(encoding="utf8"))
        project = (IOS / "Runner.xcodeproj/project.pbxproj").read_text(encoding="utf8")
        self.assertIn("BooklynnWidgetsExtension.appex in Embed Foundation Extensions", project)
        self.assertEqual(project.count("PRODUCT_BUNDLE_IDENTIFIER = com.booklynn.app.BooklynnWidgets;"), 3)
        self.assertEqual(project.count("IPHONEOS_DEPLOYMENT_TARGET = 17.0;"), 3)

    def test_widget_bundle_and_reloads_match(self):
        source = (WIDGETS / "BooklynnWidgets.swift").read_text(encoding="utf8")
        kinds = re.findall(r'case \w+ = "(\w+Widget)"', source)
        self.assertEqual(len(set(kinds)), 9)
        bundle = source.split("struct BooklynnWidgetsBundle: WidgetBundle")[1].split("#else")[0]
        dart = (ROOT / "lib/core/services/ios_widget_service.dart").read_text(encoding="utf8")
        reloads = dart.split("widgetKinds = [")[1].split("];")[0]
        for kind in kinds:
            self.assertEqual(bundle.count(kind + "()"), 1)
            self.assertIn("'" + kind + "'", reloads)

    def test_android_provider_inventory(self):
        ns = "{http://schemas.android.com/apk/res/android}"
        providers = set()
        for receiver in ElementTree.parse(ANDROID / "AndroidManifest.xml").iter("receiver"):
            for meta in receiver.findall("meta-data"):
                if meta.get(ns + "name") != "android.appwidget.provider":
                    continue
                xml = meta.get(ns + "resource").removeprefix("@")
                info = ElementTree.parse(ANDROID / "res" / (xml + ".xml")).getroot()
                self.assertIn("horizontal", info.get(ns + "resizeMode"))
                self.assertIn("vertical", info.get(ns + "resizeMode"))
                layout = info.get(ns + "initialLayout").removeprefix("@")
                self.assertTrue((ANDROID / "res" / (layout + ".xml")).exists())
                providers.add(receiver.get(ns + "name"))
        self.assertEqual(len(providers), 9)

    def test_bundle_structure_and_invalid_identifiers(self):
        ext = "PlugIns/BooklynnWidgetsExtension.appex/"
        host = dict(CFBundleExecutable="Runner", CFBundleIdentifier="com.booklynn.app",
                    CFBundleURLTypes=[dict(CFBundleURLSchemes=["booklynn"])],
                    CFBundleVersion="1", MinimumOSVersion="15.0")
        widget = dict(CFBundleExecutable="Widget", CFBundleVersion="1", MinimumOSVersion="17.0",
                      CFBundleIdentifier="com.booklynn.app.BooklynnWidgets",
                      NSExtension=dict(NSExtensionPointIdentifier="com.apple.widgetkit-extension"))
        files = {"Info.plist": plistlib.dumps(host), "Runner": b"", ext + "Widget": b""}
        with self.assertRaises(SystemExit):
            verify("", set(files), files.get, True)
        files[ext + "Info.plist"] = plistlib.dumps(widget)
        self.assertEqual(verify("", set(files), files.get, True), ext)
        revision = "a" * 40
        files["Info.plist"] = plistlib.dumps({**host, "BooklynnGitCommit": revision})
        with self.assertRaises(SystemExit):
            verify("", set(files), files.get, True, revision)
        files[ext + "Info.plist"] = plistlib.dumps({**widget, "BooklynnGitCommit": revision})
        self.assertEqual(verify("", set(files), files.get, True, revision), ext)
        with self.assertRaises(SystemExit):
            verify("", set(files), files.get, True, "b" * 40)
        for key, value in (("CFBundleIdentifier", "unrelated.id"), ("CFBundleVersion", "2"),
                           ("MinimumOSVersion", "15.0"), ("CFBundleExecutable", "Missing")):
            files[ext + "Info.plist"] = plistlib.dumps({**widget, key: value})
            with self.assertRaises(SystemExit):
                verify("", set(files), files.get, True)


if __name__ == "__main__":
    unittest.main()
