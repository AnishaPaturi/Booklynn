"""Inspect an existing IPA or a built .app without installing or modifying it."""
import argparse
import plistlib
from pathlib import Path
import subprocess
from zipfile import ZipFile

GROUP = "group.com.readingsanctuary.audiobooks"
GROUPS = "com.apple.security.application-groups"


def require(value, message):
    if not value:
        raise SystemExit(message)


def signed_identity(app):
    subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
    signed = plistlib.loads(subprocess.check_output(
        ["codesign", "-d", "--entitlements", ":-", str(app)], stderr=subprocess.DEVNULL))
    profile = plistlib.loads(subprocess.check_output(
        ["security", "cms", "-D", "-i", str(app / "embedded.mobileprovision")]))
    from datetime import datetime, timezone
    require(profile["ExpirationDate"].replace(tzinfo=timezone.utc) > datetime.now(timezone.utc),
            "Expired provisioning profile")
    grants = profile["Entitlements"]
    for ent in (signed, grants):
        require(GROUP in ent.get(GROUPS, []), "Required shared group missing from signature or profile")
    team = signed.get("com.apple.developer.team-identifier")
    require(team and team in profile["TeamIdentifier"], "Team mismatch")
    bundle = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]
    identifier = signed.get("application-identifier", "")
    require(identifier.endswith("." + bundle), "Signed app ID does not match bundle")
    from fnmatch import fnmatchcase
    require(fnmatchcase(identifier, grants["application-identifier"]), "App ID outside profile")
    return team


def verify(root, names, read, current):
    plugins = [n for n in names if n.startswith(root + "PlugIns/") and n.endswith(".appex/Info.plist")]
    widgets = [n for n in plugins if plistlib.loads(read(n)).get("NSExtension", {}).get(
        "NSExtensionPointIdentifier") == "com.apple.widgetkit-extension"]
    require(len(widgets) == 1, "Expected one embedded WidgetKit extension")
    extension = widgets[0][:-len("Info.plist")]
    host, widget = [plistlib.loads(read(p + "Info.plist")) for p in (root, extension)]
    for path, info in ((root, host), (extension, widget)):
        require(path + info["CFBundleExecutable"] in names, "Bundle executable missing")
        print(info["CFBundleIdentifier"], "minimum OS", info.get("MinimumOSVersion"),
              "profile present", path + "embedded.mobileprovision" in names)
    require(widget["CFBundleIdentifier"].startswith(host["CFBundleIdentifier"] + "."), "Invalid widget prefix")
    require("booklynn" in [scheme for item in host.get("CFBundleURLTypes", [])
                            for scheme in item.get("CFBundleURLSchemes", [])], "Missing widget URL scheme")
    if current:
        require(widget["CFBundleIdentifier"] == "com.booklynn.app.BooklynnWidgets", "Unexpected widget ID")
        require(int(widget["MinimumOSVersion"].split(".")[0]) == 17, "Expected iOS 17 widget deployment target")
        require(host["CFBundleVersion"] == widget["CFBundleVersion"], "Host and extension build numbers differ")
    return extension


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--current", action="store_true")
    parser.add_argument("--signed", action="store_true", help="macOS only, use on an extracted signed app")
    args = parser.parse_args()
    if args.bundle.is_dir():
        paths = {f.relative_to(args.bundle).as_posix() for f in args.bundle.rglob("*") if f.is_file()}
        ext = verify("", paths, lambda n: (args.bundle / n).read_bytes(), args.current)
        if args.signed:
            require(signed_identity(args.bundle) == signed_identity(args.bundle / ext),
                    "Host and extension teams differ")
    else:
        require(not args.signed, "Use --signed on an extracted .app on macOS")
        with ZipFile(args.bundle) as ipa:
            paths = set(ipa.namelist())
            hosts = [n for n in paths if n.startswith("Payload/") and
                     n.endswith(".app/Info.plist") and n.count("/") == 2]
            require(len(hosts) == 1, "Expected one application")
            verify(hosts[0][:-len("Info.plist")], paths, ipa.read, args.current)
    print("Bundle checks passed", "including signed profiles" if args.signed else "(signing unchecked)")
