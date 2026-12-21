"""Verify packaged Flutter libraries and figurine assets against this checkout."""
import argparse
import hashlib
from pathlib import Path
import zipfile


ROOT = Path(__file__).resolve().parent.parent


def verify(apk, root=ROOT):
    with zipfile.ZipFile(apk) as archive:
        members = archive.namelist()
        required = ["AndroidManifest.xml", "classes.dex",
                    "lib/arm64-v8a/libapp.so", "lib/arm64-v8a/libflutter.so"]
        for name in required:
            if members.count(name) != 1 or archive.getinfo(name).file_size == 0:
                raise ValueError(f"Missing, empty or duplicate APK member: {name}")
        for index in range(5):
            asset = f"assets/images/collectibles{index}.png"
            name = "assets/flutter_assets/" + asset
            if members.count(name) != 1 or archive.read(name) != (root / asset).read_bytes():
                raise ValueError(f"Missing, duplicate or outdated sprite sheet: {asset}")
        bad = archive.testzip()
        if bad:
            raise ValueError(f"Invalid CRC for {bad}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    args = parser.parse_args()
    verify(args.apk)
    with args.apk.open("rb") as source:
        digest = hashlib.sha256()
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    print("ARM64 libraries, five sprite sheets and ZIP integrity verified.")
    print("APK SHA-256", digest.hexdigest())
