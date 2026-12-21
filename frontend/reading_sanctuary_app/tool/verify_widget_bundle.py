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


def check_profiles(root, ext, names, read, decode):
    from datetime import datetime, timezone
    teams = []
    devices = None
    now = datetime.now(timezone.utc)
    for prefix in (root, ext):
        path = prefix + "embedded.mobileprovision"
        require(path in names, "Missing provisioning profile in " + (prefix or "host"))
        profile = decode(read(path))
        expiry = profile["ExpirationDate"].replace(tzinfo=timezone.utc)
        require(profile["CreationDate"].replace(tzinfo=timezone.utc) <= now < expiry,
                "Profile expired or not yet valid")
        grants = profile["Entitlements"]
        require(GROUP in grants.get(GROUPS, []), "Missing or renamed Booklynn App Group")
        team = grants.get("com.apple.developer.team-identifier")
        require(team and team in profile["TeamIdentifier"], "Invalid profile team")
        teams.append(team)
        bundle = plistlib.loads(read(prefix + "Info.plist"))["CFBundleIdentifier"]
        pattern = grants["application-identifier"]
        require(any((key + "." + bundle == pattern or
                     (pattern.endswith(".*") and (key + "." + bundle).startswith(pattern[:-1])))
                    for key in profile["ApplicationIdentifierPrefix"]), "Profile excludes bundle ID")
        allowed = set(profile.get("ProvisionedDevices", []))
        devices = allowed if devices is None else devices & allowed
        print(bundle, "profile expires", expiry.isoformat())
    require(teams[0] == teams[1], "Profiles belong to different teams")
    require(devices, "No common provisioned device")


def decode_profile(data):
    import shutil
    openssl = shutil.which("openssl") or "C:/Program Files/Git/mingw64/bin/openssl.exe"
    try:
        result = subprocess.run([openssl, "cms", "-verify", "-inform", "DER", "-noverify"],
                                input=data, capture_output=True, check=True)
        return plistlib.loads(result.stdout)
    except (OSError, subprocess.CalledProcessError, plistlib.InvalidFileException):
        raise SystemExit("Cannot decode profile. Check OpenSSL and profile integrity.") from None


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


def verify(root, names, read, current, commit=None):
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
    if commit:
        import re
        require(re.fullmatch("[0-9a-f]{40}", commit), "Expected full Git commit ID")
        require(host.get("BooklynnGitCommit") == commit, "Unexpected application source revision")
        require(widget.get("BooklynnGitCommit") == commit, "Unexpected widget source revision")
        print("Source revision", commit)
    if current:
        require(widget["CFBundleIdentifier"] == "com.booklynn.app.BooklynnWidgets", "Unexpected widget ID")
        require(int(widget["MinimumOSVersion"].split(".")[0]) == 17, "Expected iOS 17 widget deployment target")
        require(host["CFBundleVersion"] == widget["CFBundleVersion"], "Host and extension build numbers differ")
    return extension


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--commit", help="Expected full Git revision of the app and widget")
    parser.add_argument("--current", action="store_true")
    parser.add_argument("--signed", action="store_true", help="macOS only, use on an extracted signed app")
    parser.add_argument("--profiles", action="store_true",
                        help="Inspect device profiles using OpenSSL without verifying Apple trust or executable signatures")
    args = parser.parse_args()
    if args.bundle.is_dir():
        paths = {f.relative_to(args.bundle).as_posix() for f in args.bundle.rglob("*") if f.is_file()}
        ext = verify("", paths, lambda n: (args.bundle / n).read_bytes(), args.current, args.commit)
        if args.profiles:
            check_profiles("", ext, paths, lambda n: (args.bundle / n).read_bytes(), decode_profile)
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
            root = hosts[0][:-len("Info.plist")]
            ext = verify(root, paths, ipa.read, args.current, args.commit)
            if args.profiles:
                check_profiles(root, ext, paths, ipa.read, decode_profile)
    print("Bundle checks passed", "including signed profiles" if args.signed else "(signing unchecked)")
