#!/usr/bin/env python3
"""Fail closed on private runtime imports, Lab source membership and unsafe metadata.

Source checks are an enforceable regression gate, not a substitute for Apple review.
Use --app on the exported app to inspect linked frameworks, binary strings, signed
entitlements, and the embedded provisioning profile before distributing it.
"""
from __future__ import annotations

import argparse
import fnmatch
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

APP_ATTEST = "com.apple.developer.devicecheck.appattest-environment"
MAIN_ENTITLEMENTS = "PublicSettings/iTorahSettings.entitlements"

FORBIDDEN = (
    r"/System/Library/(?:PrivateFrameworks|PreferenceBundles)",
    r"/private/var/containers/Shared/SystemGroup",
    r"\b(?:dlopen|dlsym|NSClassFromString|NSSelectorFromString|MGCopyAnswer)\s*\(",
    r"MobileGestalt|PosterBoard(?:UI)?Services|SpringBoardUIServices|PhotosUIPrivate",
    r"\b(?:PRSService|PRSExternalSystemService|PRUISModalController|PFPosterMediaURLImage)\b",
    r"\b(?:AKProximityAuthViewController|HLPHelpViewController|PSFooterHyperlinkView)\b",
    r"SBSApplicationShortcutSystemPrivateIcon|initWithSBSApplicationShortcutIcon",
    r"ps_synchronousIconWith|prefs:|App-Prefs:",
    r"com\.apple\.(?:posterboard|posterboardservices)|mach-lookup\.global-name",
)
ALLOWED_IMPORTS = {"Core", "FeedbackUI", "Foundation", "SwiftUI", "UIKit", "Security", "LocalAuthentication",
                   "SharedSettingsKit", "Darwin", "Glibc", "CryptoKit", "Combine", "OSLog",
                   "AppIntents", "GeoToolbox", "UserNotifications", "AuthenticationServices",
                   "ActivityKit", "WidgetKit", "UniformTypeIdentifiers", "DeviceCheck",
                   "iTorahShortcutsKit", "BarkPushEngine", "BarkNotificationProcessors", "iTorahAccountKit", "iTorahAccountUI", "iTorahConduitKit", "HanlinChatUI", "HanlinLocalization", "HanlinPresentationKit"}


def write_input_list(root: Path) -> None:
    """Declare every read to Xcode; parent-directory inputs are not recursive."""
    paths = [root / "Examples/SharingPeer/SharingPeer.entitlements"]
    for relative in ("PublicSettings", "SharedSettingsKit/Sources", "iTorahSettingsNotificationService", "iTorahSettingsWidgets"):
        directory = root / relative
        paths.extend([directory, *directory.rglob("*")])
    entries = sorted({"$(SRCROOT)/" + str(p.relative_to(root)) for p in paths})
    (root / "scripts/public-target-inputs.xcfilelist").write_text("\n".join(entries) + "\n")


def project_check(root: Path) -> dict:
    """Inspect the actual PBX source phase, not just the generator specification."""
    if sys.platform != "darwin":
        return {"generated_project_gate": "requires_macos"}
    project = root / "iTorahSettings.xcodeproj/project.pbxproj"
    data = json.loads(run(["/usr/bin/plutil", "-convert", "json", "-o", "-", str(project)]))
    objects = data["objects"]
    targets = [v for v in objects.values() if v.get("isa") == "PBXNativeTarget"
               and v.get("name") == "iTorahSettings"]
    if len(targets) != 1:
        raise ValueError("Expected exactly one public application target")
    target = targets[0]
    for obj in objects.values():
        if obj.get("isa") != "PBXNativeTarget":
            continue
        for config in objects[obj["buildConfigurationList"]]["buildConfigurations"]:
            path = objects[config]["buildSettings"].get("CODE_SIGN_ENTITLEMENTS")
            if (path == MAIN_ENTITLEMENTS) != (obj is target):
                raise ValueError("Only iTorahSettings must use the main App Attest entitlements")
    resolved = {}

    def visit(identifier: str, parent: Path) -> None:
        obj = objects[identifier]
        tree = obj.get("sourceTree", "<group>")
        path = Path(obj.get("path", ""))
        if tree == "<group>":
            path = parent / path
        elif tree == "SOURCE_ROOT":
            path = Path(path)
        else:
            return
        resolved[identifier] = path.as_posix()
        for child in obj.get("children", []):
            visit(child, path)

    visit(objects[data["rootObject"]]["mainGroup"], Path())
    compiled = []
    for phase_id in target["buildPhases"]:
        phase = objects[phase_id]
        if phase["isa"] == "PBXSourcesBuildPhase":
            compiled.extend(resolved[objects[b]["fileRef"]] for b in phase.get("files", []))
    expected = {str(p.relative_to(root)) for p in (root / "PublicSettings").rglob("*.swift")}
    if set(compiled) != expected or len(compiled) != len(expected):
        raise ValueError("Generated production source phase differs from the reviewed PublicSettings sources")
    allowed_target_deps = {"iTorahSettingsNotificationService", "iTorahSettingsWidgets"}
    dep_names = {objects[objects[d]["target"]]["name"] for d in target.get("dependencies", [])}
    if not dep_names.issubset(allowed_target_deps):
        raise ValueError(f"Production target must not depend on Lab or QA targets: {dep_names - allowed_target_deps}")
    products = {objects[p].get("productName") for p in target.get("packageProductDependencies", [])}
    if products != {"iTorahDiagnosticsKit", "SharedSettingsKit", "iTorahShortcutsKit", "BarkPushEngine", "BarkNotificationProcessors", "iTorahAccountKit", "iTorahAccountUI", "iTorahConduitKit", "HanlinChatUI", "HanlinLocalization", "HanlinPresentationKit"}:
        raise ValueError(f"Unreviewed production package dependency: {products}")
    return {"generated_project_gate": "passed", "public_compiled_sources": len(compiled)}


def source_check(root: Path) -> dict:
    failures = []
    files = sorted([*root.joinpath("PublicSettings").rglob("*.swift"),
                    *root.joinpath("SharedSettingsKit/Sources").rglob("*.swift"),
                    *root.joinpath("iTorahSettingsNotificationService").rglob("*.swift"),
                    *root.joinpath("iTorahSettingsWidgets").rglob("*.swift")])
    if not files:
        failures.append("Public sources are missing")
    for file in files:
        if file.is_symlink():
            failures.append(f"Source symlink is forbidden: {file.relative_to(root)}")
        text = file.read_text()
        # Comments remain checked: no dormant private-code fragments in shipping sources.
        for pattern in FORBIDDEN:
            if re.search(pattern, text):
                failures.append(f"{file.relative_to(root)}: prohibited dependency {pattern}")
        for module in re.findall(r"(?m)^\s*(?:@preconcurrency\s+)?import\s+(\w+)", text):
            if module not in ALLOWED_IMPORTS:
                failures.append(f"Unreviewed module {module}: {file.relative_to(root)}")
    config = root.joinpath("project.yml").read_text()
    production = config.split("  iTorahSettings:\n", 1)[1].split("  iTorahSettingsNotificationService:\n", 1)[0]
    if "path: PublicSettings" not in production or "Preferences" in production:
        failures.append("Production target must only compile PublicSettings and SharedSettingsKit")
    if "SWIFT_OBJC_BRIDGING_HEADER" in production or "OTHER_LDFLAGS" in production:
        failures.append("Unreviewed bridging header/linker flags in public target")
    spec = (root / "project.yml").read_text()
    for package, setting in (("iTorahDiagnosticsKit", "DIAGNOSTICS_REVISION"),
                             ("iTorahAccountKit", "ACCOUNT_KIT_REVISION")):
        pin = re.search(rf"(?m)^  {package}:\n    url: [^\n]+\n    revision: ([a-f0-9]{{40}})$", spec)
        if not pin or not re.search(rf"(?m)^        {setting}: {pin[1]}$", spec):
            failures.append(f"{package} report revision must match the resolved package pin")
    plist = plistlib.loads(root.joinpath("PublicSettings/Info.plist").read_bytes())
    if plist.get("NSAppTransportSecurity", {}).get("NSAllowsArbitraryLoads"):
        failures.append("ATS arbitrary-loads exception is not permitted")
    ent = plistlib.loads(root.joinpath(MAIN_ENTITLEMENTS).read_bytes())
    if set(ent) != {"aps-environment", APP_ATTEST, "com.apple.developer.applesignin", "com.apple.developer.healthkit", "com.apple.developer.usernotifications.communication", "com.apple.developer.usernotifications.time-sensitive", "com.apple.security.application-groups", "keychain-access-groups"}:
        failures.append("Unreviewed production entitlement")
    if ent.get(APP_ATTEST) != "production":
        failures.append("Missing or invalid production App Attest entitlement")
    main_setting = f"CODE_SIGN_ENTITLEMENTS: {MAIN_ENTITLEMENTS}"
    if main_setting not in production or spec.count(main_setting) != 1:
        failures.append("Only iTorahSettings must use the main App Attest entitlements")
    for path in re.findall(r"(?m)^\s*CODE_SIGN_ENTITLEMENTS: (\S+)$", spec):
        if path != MAIN_ENTITLEMENTS and APP_ATTEST in plistlib.loads((root / path).read_bytes()):
            failures.append(f"App Attest is reserved for iTorahSettings: {path}")
    if ent.get("aps-environment") not in {"development", "production"}:
        failures.append("Invalid aps-environment entitlement")
    if ent.get("com.apple.security.application-groups") != ["group.com.itorah.shared"]:
        failures.append("Wrong App Group")
    if ent.get("keychain-access-groups") != ["$(AppIdentifierPrefix)com.itorah.shared.credentials"]:
        failures.append("Wrong Keychain group; must use the provisioning AppIdentifierPrefix")
    if plist.get("SharedKeychainAccessGroup") != "$(AppIdentifierPrefix)com.itorah.shared.credentials":
        failures.append("SDK access group does not match entitlements")
    if failures:
        raise ValueError("\n".join(failures))
    return {"source_gate": "passed", "swift_files": len(files), "lab_sources_in_public_spec": 0,
            **project_check(root)}


def run(command: list[str]) -> bytes:
    result = subprocess.run(command, capture_output=True)
    if result.returncode:
        raise ValueError(f"{command[0]} verification failed with status {result.returncode}")
    return result.stdout


def app_check(app: Path) -> dict:
    info = plistlib.loads(app.joinpath("Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != "com.itorah.settings":
        raise ValueError("Unexpected app bundle identifier")
    executable = app / info["CFBundleExecutable"]
    run(["/usr/bin/codesign", "--verify", "--deep", "--strict", str(app)])
    signed = plistlib.loads(run(["/usr/bin/codesign", "--display", "--entitlements", "-", "--xml", str(app)]))
    if signed.get(APP_ATTEST) != "production":
        raise ValueError("Signed app is missing production App Attest")
    # openssl cms is read-only and does not import certificates into the login keychain.
    profile = plistlib.loads(run(["/usr/bin/openssl", "cms", "-verify", "-inform", "DER", "-in",
                                 str(app / "embedded.mobileprovision"), "-noverify"]))
    allowed = profile["Entitlements"]
    group = info.get("SharedKeychainAccessGroup", "")
    if not group or "$" in group or group not in signed.get("keychain-access-groups", []):
        raise ValueError("Built SDK group does not match signed Keychain entitlements")
    if not any(fnmatch.fnmatchcase(group, x) for x in allowed.get("keychain-access-groups", [])):
        raise ValueError("Provisioning profile does not authorize the Keychain group")
    shared = "group.com.itorah.shared"
    if shared not in signed.get("com.apple.security.application-groups", []) or shared not in allowed.get("com.apple.security.application-groups", []):
        raise ValueError("App Group is absent from signed app/profile")
    if signed.get("get-task-allow") or allowed.get("get-task-allow"):
        raise ValueError("Distribution app must not enable debugging")
    linked = run(["/usr/bin/otool", "-L", str(executable)]).decode()
    if "/PrivateFrameworks/" in linked:
        raise ValueError("A linked private framework remains")
    strings = run(["/usr/bin/strings", "-a", str(executable)]).decode(errors="replace")
    for pattern in FORBIDDEN:
        if re.search(pattern, strings):
            raise ValueError(f"Prohibited binary string: {pattern}")
    # These debug entrypoints must never survive a production archive.
    if any(flag in strings for flag in ("--sharing-write", "--ui-parity-reference", "--itorah-account-fixture")):
        raise ValueError("Debug-only QA entrypoints remain in Release")
    if list(app.glob("**/SharingPeer.app")):
        raise ValueError("QA peer must not be embedded in distribution")
    return {"binary_gate": "passed", "bundle": info["CFBundleIdentifier"],
            "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"],
            "app_group": shared, "keychain_group": group, "profile_uuid": profile["UUID"],
            "profile_expiry": str(profile["ExpirationDate"])}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--app", type=Path)
    parser.add_argument("--write-input-list", action="store_true")
    args = parser.parse_args()
    try:
        if args.write_input_list:
            write_input_list(args.root)
            raise SystemExit(0)
        receipt = source_check(args.root)
        if args.app:
            receipt.update(app_check(args.app))
        print(json.dumps(receipt, indent=2))
    except (ValueError, KeyError, FileNotFoundError, IndexError) as error:
        raise SystemExit(f"Public distribution gate FAILED: {error}")
