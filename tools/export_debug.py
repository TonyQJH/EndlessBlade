#!/usr/bin/env python3
"""Stage and verify Godot 4.8 debug builds. Never use a developer signing identity."""

import argparse
import configparser
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import shutil
import struct
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile


ROOT = Path(__file__).resolve().parents[1]
VERSION = "4.8.stable.official.6b1d9928d"
HOST = {"darwin": "macos", "win32": "windows", "linux": "linux"}.get(sys.platform)
PACKAGE = "org.endlessblade.game.debug"
TARGETS = {
    "android": ("Android", "EndlessBlade-debug-unsigned.apk", ["android_debug.apk"]),
    "macos": ("macOS", "EndlessBlade.app", ["macos.zip"]),
    "windows": ("Windows Desktop", "EndlessBlade.exe",
                ["windows_debug_x86_64.exe", "windows_debug_x86_64_console.exe"]),
}
# SHA-256 of the official 4.8-stable files. Only these template entries are installed.
TEMPLATES = {
    "version.txt": "e176cfdca00931c30c1f60a3958fd0003733c662b59e8d60e551c20c71373d4f",
    "icudt_godot.dat": "9d0c71952bcb1d0109e4ec345a2e5df5398e1a4866e5af589c381a01b17202c5",
    "android_debug.apk": "1814b37b1cb96da6ea6215fefeba2fe48c352f6c1c1a082493dc2bd2031cb023",
    "macos.zip": "f96640cbbf5c126cd32f021459a08635e184aa04a7d98aabf10cbaec97946197",
    "windows_debug_x86_64.exe": "041d12f97eb9ec348c6d83c0797f8555b0443f3967e277d2997a2476dc1f185e",
    "windows_debug_x86_64_console.exe": "fcbe56377ade52d361246e4e20e735802bfdbae4e9cfb82ef31c568a2c146908",
}
EDITORS = {
    "linux": ("linux.x86_64.zip", "Godot_v4.8-stable_linux.x86_64",
              "df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893"),
    "macos": ("macos.arm64.zip", "Godot.app/Contents/MacOS/Godot",
              "dfeed8673bc0795672fd895cec7ec0b0a7fe11185b1bff75cfe9883af6f1868a"),
    "windows": ("win64.exe.zip", "Godot_v4.8-stable_win64_console.exe",
                "a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001"),
}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def isolated_environment(home):
    # Do not inherit signing variables, Android user files or the developer's Godot settings.
    env = {k: os.environ[k] for k in ("PATH", "SystemRoot", "WINDIR", "PATHEXT", "COMSPEC") if k in os.environ}
    for key, subdir in {
        "HOME": "", "CFFIXED_USER_HOME": "", "USERPROFILE": "", "ANDROID_USER_HOME": ".android",
        "APPDATA": "AppData/Roaming", "LOCALAPPDATA": "AppData/Local",
        "XDG_CONFIG_HOME": ".config", "XDG_DATA_HOME": ".local/share", "XDG_CACHE_HOME": ".cache",
        "TMP": "tmp", "TEMP": "tmp", "TMPDIR": "tmp",
    }.items():
        (home / subdir).mkdir(parents=True, exist_ok=True)
        env[key] = str(home / subdir)
    env["LANG"] = "en_US.UTF-8"
    return env


def fetch_official(work, env):
    """Explicit opt-in for ephemeral CI hosts; never install in a user's home."""
    def download(slug):
        path = work / slug
        url = "https://godot-releases.nbg1.your-objectstorage.com/4.8-stable/Godot_v4.8-stable_" + slug
        print("Downloading", slug, flush=True)
        subprocess.run(["curl", "-q", "-fsS", "--retry", "2", "--max-time", "600",
                        "--proto", "=https", "-o", path, url], check=True, env=env)
        return path

    slug, binary, checksum = EDITORS[HOST]
    archive = download(slug)
    require(sha256(archive) == checksum, "Incorrect Godot editor SHA-256")
    if HOST == "macos":
        subprocess.run(["ditto", "-x", "-k", archive, work], check=True, env=env)
    else:
        with zipfile.ZipFile(archive) as z:
            z.extractall(work)
        (work / binary).chmod(0o755)
    return work / binary, download("export_templates.tpz")


def install_templates(source, data, targets):
    dest = data / "export_templates/4.8.stable"
    dest.mkdir(parents=True)
    files = ["version.txt", "icudt_godot.dat"]
    for target in targets:
        files.extend(TARGETS[target][2])
    if source.is_dir():
        for name in files:
            shutil.copyfile(source / name, dest / name)
    else:
        with zipfile.ZipFile(source) as z:
            for name in files:
                with z.open("templates/" + name) as src, (dest / name).open("wb") as out:
                    shutil.copyfileobj(src, out)
    for name in files:
        require(sha256(dest / name) == TEMPLATES[name], f"Incorrect 4.8-stable template SHA-256: {name}")


def configure_android(config, env, sdk, jdk):
    sdk, jdk = sdk.expanduser().resolve(), jdk.expanduser().resolve()
    for path in (jdk / "bin/java", sdk / "platform-tools/adb", sdk / "cmdline-tools/latest/bin/apkanalyzer",
                 sdk / "platforms/android-36/android.jar", sdk / "build-tools/36.0.0/zipalign"):
        require(path.is_file(), f"Missing Android prerequisite: {path}")
    env.update(JAVA_HOME=str(jdk), ANDROID_HOME=str(sdk), ANDROID_SDK_ROOT=str(sdk),
               JAVA_TOOL_OPTIONS=f'-Duser.home="{env["HOME"]}"', PATH=str(jdk / "bin") + os.pathsep + env["PATH"])
    config.mkdir(parents=True, exist_ok=True)
    (config / "editor_settings-4.8.tres").write_text(
        '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
        f'export/android/android_sdk_path = {json.dumps(str(sdk))}\n'
        f'export/android/java_sdk_path = {json.dumps(str(jdk))}\n'
        'export/android/shutdown_adb_on_exit = false\n', encoding="utf-8")


def stage_project(project):
    # Do not copy .godot, even on repeat builds: it can contain both stale imports and credentials.
    files = {Path(p) for p in ("project.godot", "export_presets.cfg", "LICENSE", "assets/ASSETS_CREDITS.md",
                              "assets/ui/OFL.txt", "assets/ui/OFL-serif.txt", "assets/motion/SOURCES.md",
                              "assets/audio/impacts.json", "assets/audio/voices/cast.json", "assets/audio/ui.json")}
    # The .glb.import sidecars reference these editor-only postprocessors. Never ship them.
    for script in ("fit_gear.gd", "grip_pose.gd"):
        files.update(Path("tools/import") / (script + suffix) for suffix in ("", ".uid"))
    allowed = {"src": {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres"},
               "assets": {".glb", ".png", ".jpg", ".hdr", ".webp", ".svg", ".ttf", ".tres", ".ogg", ".mp3", ".wav"}}
    excluded = {"docs", "screenshots", "tests", "tools", "reports", "external", "tmp", "temp", "dist", "build"}
    for top, extensions in allowed.items():
        for parent, dirs, names in os.walk(ROOT / top):
            dirs[:] = [d for d in dirs if not d.startswith(".") and d.lower() not in excluded]
            for name in names:
                path = (Path(parent) / name).relative_to(ROOT)
                base = path.with_suffix("") if path.suffix in (".import", ".uid") else path
                if not name.startswith(".") and base.suffix in extensions:
                    files.add(path)

    digest = hashlib.sha256()
    for path in sorted(files):
        require(not (ROOT / path).is_symlink(), f"Runtime symlink not allowed: {path}")
        dest = project / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / path, dest)
        digest.update(f"{path.as_posix()}\0{sha256(dest)}\n".encode())
    print("Staged inputs SHA-256:", digest.hexdigest(), flush=True)

    presets = configparser.ConfigParser(interpolation=None)
    presets.read(project / "export_presets.cfg", encoding="utf-8")
    for index, key, value in [(0, "package/signed", "false"), (0, "gradle_build/use_gradle_build", "false"),
                              (1, "codesign/codesign", "0"), (1, "notarization/notarization", "0"),
                              (2, "codesign/enable", "false")]:
        require(presets.get(f"preset.{index}.options", key, fallback=None) == value,
                f"Refusing non-debug build settings: {key} must be {value}")
    return {p.as_posix() for p in files
            if p.parts[0] != "tools" and p.suffix not in (".uid", ".import", ".godot", ".cfg")}


def godot(command, cwd, env, timeout=900):
    proc = subprocess.run(command, cwd=cwd, env=env, text=True, encoding="utf-8", errors="replace",
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    log = re.sub(r"\x1b\[[0-9;]*m", "", proc.stdout)
    errors = [line for line in log.splitlines() if "ERROR:" in line]
    if proc.returncode or errors:
        raise RuntimeError(f"Godot exited {proc.returncode}:\n" + "\n".join(errors[:10]) + "\n" + log[-1800:])
    for line in log.splitlines():
        if line.startswith(("WARNING:", "Metal ")):
            print(line)
    return log


def pack_files(path):
    # Godot 4.8 PCK v4: directory offset at byte 32; each path precedes 36 bytes of entry metadata.
    with path.open("rb") as pack:
        magic, fmt, major, minor, _, flags, _, offset = struct.unpack("<4sIIIIIQQ", pack.read(40))
        require((magic, fmt, major, minor) == (b"GDPC", 4, 4, 8) and not flags & 1, f"Unexpected PCK: {path}")
        pack.seek(offset)
        count, = struct.unpack("<I", pack.read(4))
        names = set()
        for _ in range(count):
            length, = struct.unpack("<I", pack.read(4))
            require(0 < length < 8192, "Invalid PCK entry length")
            names.add(pack.read(length).rstrip(b"\0").decode())
            pack.seek(36, 1)
        require(len(names) == count, "Duplicate PCK paths")
        return names


def inspect_apk(apk, env):
    sdk = Path(env["ANDROID_HOME"])
    build = sdk / "build-tools/36.0.0"
    subprocess.run([build / "zipalign", "-c", "-P", "16", "4", apk], env=env, check=True)
    verify = subprocess.run([build / "apksigner", "verify", apk], env=env, capture_output=True, text=True)
    require(verify.returncode == 1 and "Missing META-INF/MANIFEST.MF" in verify.stdout + verify.stderr,
            "APK must be unsigned; unexpected apksigner result")
    manifest = ET.fromstring(subprocess.check_output(
        [sdk / "cmdline-tools/latest/bin/apkanalyzer", "manifest", "print", apk], env=env))
    android = "{http://schemas.android.com/apk/res/android}"
    require(manifest.get("package") == PACKAGE, "Wrong debug package ID")
    app = manifest.find("application")
    require(app is not None and app.get(android + "debuggable") == "true", "Not an Android debug application")
    require(any(a.get(android + "screenOrientation") in ("0", "landscape") for a in app.findall("activity")),
            "Expected landscape orientation")
    require(any(m.get(android + "name") == "org.godotengine.rendering.method" and m.get(android + "value") == "mobile"
                for m in app.findall("meta-data")), "Expected the Mobile renderer")
    features = {f.get(android + "name"): f.get(android + "required") for f in manifest.findall("uses-feature")}
    require(features.get("android.hardware.vulkan.version") == "false", "Expected Vulkan with GLES fallback")
    permissions = {p.get(android + "name") for p in manifest.findall("uses-permission")}
    require(permissions == {"android.permission.VIBRATE"}, f"Unexpected permissions: {permissions}")
    with zipfile.ZipFile(apk) as z:
        abis = {n.split("/")[1] for n in z.namelist() if n.startswith("lib/")}
        require(abis == {"arm64-v8a"} and "lib/arm64-v8a/libgodot_android.so" in z.namelist(),
                f"Wrong Android ABI: {abis}")
        require(z.testzip() is None, "Failed APK CRC check")
        return {n[7:] for n in z.namelist() if n.startswith("assets/")}


def installable_test_copy(apk, env, work):
    """Give an already inspected debug APK its own disposable, non-release identity."""
    keytool = Path(env["JAVA_HOME"]) / "bin/keytool"
    tools = Path(env["ANDROID_HOME"]) / "build-tools/36.0.0"
    key = work / "throwaway.p12"
    target = apk.with_name("EndlessBlade-debug.apk")
    local = dict(env, EB_TEMPORARY_PIN=secrets.token_urlsafe(28))
    subprocess.run([keytool, "-genkeypair", "-storetype", "PKCS12", "-keystore", key, "-alias", "test",
                    "-storepass:env", "EB_TEMPORARY_PIN", "-dname", "CN=EndlessBlade Disposable Debug",
                    "-keyalg", "RSA", "-keysize", "3072", "-validity", "365", "-noprompt"],
                   env=local, check=True, timeout=90)
    subprocess.run([tools / "apksigner", "sign", "--ks", key, "--ks-key-alias", "test",
                    "--ks-pass", "env:EB_TEMPORARY_PIN", "--v4-signing-enabled", "false",
                    "--out", target, apk], env=local, check=True, timeout=120)
    subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", target], env=env, check=True)
    result = subprocess.check_output([tools / "apksigner", "verify", "--verbose", "--print-certs", target],
                                     env=env, text=True, timeout=120)
    require("CN=EndlessBlade Disposable Debug" in result and
            re.search(r"Verified using v[23] scheme .*: true", result), "Unexpected APK test signature")
    with zipfile.ZipFile(apk) as before, zipfile.ZipFile(target) as after:
        require(after.testzip() is None and all(after.getinfo(item.filename).CRC == item.CRC
                for item in before.infolist()), "Signing changed the unsigned payload")
    print(f"Verified temporary debug signature: {target} (not an update or release identity)", flush=True)


def inspect(target, output, env, inputs):
    if target == "android":
        files = inspect_apk(output, env)
    elif target == "macos":
        contents = output / "Contents"
        info = plistlib.loads((contents / "Info.plist").read_bytes())
        require(info["CFBundleIdentifier"] == PACKAGE, "Wrong macOS bundle ID")
        executable = contents / "MacOS" / info["CFBundleExecutable"]
        arches = subprocess.check_output(["lipo", "-archs", executable], env=env, text=True).split()
        require(set(arches) == {"arm64", "x86_64"}, f"Wrong macOS architecture: {arches}")
        files = pack_files(contents / "Resources/EndlessBlade.pck")
    else:
        for binary in (output, output.with_suffix(".console.exe")):
            with binary.open("rb") as exe:
                exe.seek(60)
                exe.seek(struct.unpack("<I", exe.read(4))[0])
                require(exe.read(6) == b"PE\0\0\x64\x86", f"Not a Windows x64 executable: {binary}")
        files = pack_files(output.with_suffix(".pck"))

    generated = {"project.binary", "_cl_", "assets.sparsepck", ".godot/uid_cache.bin",
                 ".godot/global_script_class_cache.cfg"}
    actual = {name[:-1] if name.endswith(".gdc") else name.removesuffix(".remap").removesuffix(".import")
              for name in files - generated if not name.startswith((".godot/imported/", ".godot/exported/"))}
    require("project.binary" in files, "Missing compiled project settings")
    require(not inputs - actual, f"Missing runtime paths: {sorted(inputs - actual)[:12]}")
    require(not actual - inputs, f"Unexpected runtime paths: {sorted(actual - inputs)[:12]}")
    print(f"{target}: {len(files)} entries, {len(inputs)} runtime inputs checked: {output}", flush=True)


def smoke_test(target, output, mode, work):
    binary = output / "Contents/MacOS/EndlessBlade" if target == "macos" else output.with_suffix(".console.exe")
    # Passing --rendering-driver alone overrides the project's Mobile method with Forward+ in 4.8.
    options = ["--headless"] if mode == "headless" else ["--audio-driver", "Dummy"]
    home = work / "smoke-home"
    env = isolated_environment(home)
    log = home / "smoke.log"
    text = godot([binary, *options, "--log-file", log, "--", "--verify-title"], home, env, timeout=120)
    if log.is_file():
        text += log.read_text(encoding="utf-8", errors="replace")
    require(f"Godot Engine v{VERSION}" in text and "EndlessBlade title ready" in text
            and "ERROR:" not in text and "leaked at exit" not in text, "Clean title and shutdown not confirmed")
    if mode == "metal":
        require(re.search(r"Metal .* - (?:Forward )?Mobile - ", text), "Metal Mobile startup not confirmed")
    print(f"{target}: {mode} startup and exit OK", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=[*TARGETS, "all"])
    tools = parser.add_mutually_exclusive_group(required=True)
    tools.add_argument("--templates", type=Path, help="Official 4.8.stable directory or export_templates.tpz")
    tools.add_argument("--fetch-official", action="store_true", help="Download editor + templates into temporary storage")
    parser.add_argument("--godot", default="godot", help="Editor executable for use with --templates")
    parser.add_argument("--out", type=Path, default=ROOT / "build/debug", help="Parent for a fresh run directory")
    parser.add_argument("--smoke", choices=["headless", "metal"], help="Verify native title and clean shutdown")
    parser.add_argument("--installable-apk", action="store_true",
                        help="Also make an installable debug APK with a new disposable test certificate")
    parser.add_argument("--android-sdk", type=Path, default=os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
                        or Path.home() / "Library/Android/sdk")
    parser.add_argument("--java-home", type=Path, default=os.getenv("JAVA_HOME")
                        or Path("/Applications/Android Studio.app/Contents/jbr/Contents/Home"))
    args = parser.parse_args()
    targets = list(TARGETS) if args.target == "all" else [args.target]
    require(HOST in EDITORS, "Unsupported build host")
    require("macos" not in targets or HOST == "macos", "Build the universal .app on macOS")
    require("android" not in targets or HOST != "windows", "Build the APK on Linux or macOS")
    require(not args.installable_apk or "android" in targets, "--installable-apk requires android or all")
    require(not args.smoke or HOST in targets, "Native smoke test requires a build for this host")
    require(args.smoke != "metal" or HOST == "macos", "Metal smoke test requires macOS")

    with tempfile.TemporaryDirectory(prefix="eb-export-", dir="/private/tmp" if HOST == "macos" else None) as tmp:
        work = Path(tmp)
        env = isolated_environment(work / "home")
        if args.fetch_official:
            editor, source = fetch_official(work, env)
        else:
            editor, source = shutil.which(os.path.expanduser(args.godot)), args.templates.expanduser()
            require(editor, f"Editor not found: {args.godot}")
            editor = Path(editor).absolute()
        if HOST == "windows":
            # A self-contained editor does not use the Windows account's Godot settings.
            if editor.parent != work:
                for name in {editor.name, editor.name.replace("_console.exe", ".exe")}:
                    shutil.copyfile(editor.parent / name, work / name)
                editor = work / editor.name
            (work / "_sc_").touch()
            config = data = work / "editor_data"
        elif HOST == "macos":
            config = data = work / "home/Library/Application Support/Godot"
        else:
            config, data = Path(env["XDG_CONFIG_HOME"]) / "godot", Path(env["XDG_DATA_HOME"]) / "godot"
        version = godot([editor, "--version"], work, env, timeout=30).strip()
        require(version == VERSION, f"Expected {VERSION}, got {version}")
        print("Godot", version, flush=True)
        install_templates(source, data, targets)
        if "android" in targets:
            configure_android(config, env, args.android_sdk, args.java_home)
        project = work / "project"
        inputs = stage_project(project)
        parent = args.out.expanduser().resolve()
        parent.mkdir(parents=True, exist_ok=True)
        if ROOT in parent.parents:
            (parent / ".gdignore").touch(exist_ok=True)
        result = Path(tempfile.mkdtemp(prefix="run-", dir=parent))
        for target in targets:
            preset, name, _ = TARGETS[target]
            output = result / target / name
            output.parent.mkdir()
            print("Exporting", preset, flush=True)
            godot([editor, "--headless", "--path", project, "--export-debug", preset, output], project, env)
            inspect(target, output, env, inputs)
            if target == "android" and args.installable_apk:
                installable_test_copy(output, env, work)
        if args.smoke:
            smoke_test(HOST, result / HOST / TARGETS[HOST][1], args.smoke, work)
        sums = [f"{sha256(p)}  {p.relative_to(result).as_posix()}\n" for p in sorted(result.rglob("*")) if p.is_file()]
        (result / "SHA256SUMS").write_text("".join(sums), encoding="utf-8")
        print("".join(sums), f"Verified debug builds: {result}", sep="")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.SubprocessError, zipfile.BadZipFile, struct.error) as error:
        sys.exit(f"Build failed: {error}")
