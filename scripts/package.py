#!/usr/bin/env python3
"""Build, sign, and optionally notarize Snip for macOS.

    python3 scripts/package.py                  local Developer ID build if configured, else ad hoc
    python3 scripts/package.py --require-signing

Signing is configured by environment variables only. With none of
them set, the build is ad hoc. With only some set, packaging stops so a
half-configured release never ships unnoticed. SNIP_REQUIRE_SIGNING=1, or
--require-signing, makes an unsigned build an error too.

    SNIP_MACOS_IDENTITY          Developer ID Application identity in the keychain,
                                 e.g. "Developer ID Application: DevSQL, LLC (TEAMID)"
    SNIP_NOTARY_API_KEY_JSON     App Store Connect API key in rcodesign's unified JSON
    SNIP_NOTARY_PROFILE          or a profile saved with `xcrun notarytool store-credentials`

Output under build/:
    Snip.app
    Snip-<version>-macos.zip
"""
from __future__ import annotations

import argparse
import base64
import binascii
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
APP = BUILD / "Snip.app"
VERSION = (ROOT / "VERSION").read_text().strip()
BUNDLE_ID = "com.snip.app"
REQUIRE = "SNIP_REQUIRE_SIGNING"


class BuildError(Exception):
    pass


def run(cmd, **kw):
    print("+", " ".join(str(c) for c in cmd), flush=True)
    subprocess.run(cmd, check=True, **kw)


def mac_settings(env, require):
    identity = env.get("SNIP_MACOS_IDENTITY", "").strip()
    notary_json = env.get("SNIP_NOTARY_API_KEY_JSON", "").strip()
    profile = env.get("SNIP_NOTARY_PROFILE", "").strip()
    if not (identity or notary_json or profile):
        if require:
            raise BuildError(
                "signing is required, but SNIP_MACOS_IDENTITY and a notary key or profile are not set"
            )
        return None
    if not identity:
        raise BuildError("macOS signing is partly configured; also set: SNIP_MACOS_IDENTITY")
    if not (notary_json or profile):
        raise BuildError(
            "macOS signing is partly configured; also set: SNIP_NOTARY_API_KEY_JSON or SNIP_NOTARY_PROFILE"
        )
    return {"identity": identity, "notary_json": notary_json, "notary_profile": profile}


def notary_key(raw):
    try:
        data = json.loads(raw)
        issuer = data["issuer_id"]
        key_id = data["key_id"]
        der = base64.b64decode(data["private_key"], validate=True)
    except (ValueError, KeyError, TypeError, binascii.Error) as exc:
        raise BuildError(
            "SNIP_NOTARY_API_KEY_JSON is not rcodesign API key JSON "
            "(want issuer_id, key_id, private_key): %s" % exc
        ) from exc
    if not (issuer and key_id and der):
        raise BuildError("SNIP_NOTARY_API_KEY_JSON has empty fields")
    body = "\n".join(textwrap.wrap(base64.b64encode(der).decode(), 64))
    pem = "-----BEGIN PRIVATE KEY-----\n%s\n-----END PRIVATE KEY-----\n" % body
    return issuer, key_id, pem


def notarize(zip_path, cfg):
    cmd = ["xcrun", "notarytool", "submit", str(zip_path), "--wait", "--timeout", "30m"]
    with tempfile.TemporaryDirectory(prefix="snip-notary-") as tmp:
        os.chmod(tmp, 0o700)
        if cfg["notary_json"]:
            issuer, key_id, pem = notary_key(cfg["notary_json"])
            key = os.path.join(tmp, "AuthKey.p8")
            fd = os.open(key, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, "w") as handle:
                handle.write(pem)
            cmd += ["--key", key, "--key-id", key_id, "--issuer", issuer]
        else:
            cmd += ["--keychain-profile", cfg["notary_profile"]]
        print("notarizing %s (this waits for Apple, usually a few minutes)" % Path(zip_path).name, flush=True)
        proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0 or not re.search(r"status:\s*Accepted", proc.stdout or "", re.I):
        raise BuildError("notarization did not succeed:\n%s%s" % (proc.stdout, proc.stderr))


def assemble_app():
    env = dict(os.environ, MACOSX_DEPLOYMENT_TARGET="14.0")
    run(
        [
            "swift",
            "build",
            "-c",
            "release",
            "--arch",
            "arm64",
            "--arch",
            "x86_64",
        ],
        cwd=ROOT,
        env=env,
    )
    binary = ROOT / ".build" / "apple" / "Products" / "Release" / "Snip"
    if not binary.exists():
        # Older SwiftPM layouts put the universal binary under .build/Release.
        fallback = ROOT / ".build" / "Release" / "Snip"
        binary = fallback if fallback.exists() else binary
    if not binary.exists():
        raise BuildError("release binary not found after swift build")

    shutil.rmtree(APP, ignore_errors=True)
    macos = APP / "Contents" / "MacOS"
    macos.mkdir(parents=True)
    shutil.copy2(binary, macos / "Snip")
    plist = (ROOT / "Info.plist").read_text().replace("__VERSION__", VERSION)
    (APP / "Contents" / "Info.plist").write_text(plist)


def sign_app(cfg):
    cmd = ["codesign", "--force", "--sign", cfg["identity"] if cfg else "-", "--identifier", BUNDLE_ID]
    if cfg:
        cmd += ["--options", "runtime", "--timestamp"]
    run(cmd + [str(APP)])
    run(["codesign", "--verify", "--strict", "--verbose=2", str(APP)])


def zip_app():
    out = BUILD / ("Snip-%s-macos.zip" % VERSION)
    out.unlink(missing_ok=True)
    run(["ditto", "-c", "-k", "--keepParent", str(APP), str(out)])
    return out


def package(require=False):
    BUILD.mkdir(parents=True, exist_ok=True)
    cfg = mac_settings(os.environ, require or os.environ.get(REQUIRE) == "1")
    assemble_app()
    sign_app(cfg)
    archive = zip_app()
    if cfg:
        notarize(archive, cfg)
        run(["xcrun", "stapler", "staple", str(APP)])
        run(["xcrun", "stapler", "validate", str(APP)])
        archive = zip_app()
    return archive, "signed and notarized" if cfg else "ad hoc, not notarized"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--require-signing", action="store_true")
    args = parser.parse_args()
    try:
        archive, how = package(require=args.require_signing)
    except (BuildError, subprocess.CalledProcessError) as exc:
        sys.exit("error: %s" % exc)
    print("%s  %d KB  (%s)" % (archive.relative_to(ROOT), archive.stat().st_size / 1024, how))


if __name__ == "__main__":
    main()
