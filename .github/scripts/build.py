"""Check Slack Water and export a versioned release for each revision in a push."""

import hashlib
import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path


def run(args, cwd):
    subprocess.run(args, cwd=cwd, check=True)


def godot(args, cwd, *, binary=None, signing=False):
    env = os.environ.copy()
    if not signing:
        for key in tuple(env):
            if key.startswith("GODOT_ANDROID_KEYSTORE_"):
                del env[key]
    result = subprocess.run(
        [binary or env["GODOT_BIN"], "--headless", *args],
        cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, timeout=300,
    )
    print(result.stdout, end="", flush=True)
    if result.returncode or re.search(r"^(?:SCRIPT |SHADER )?ERROR:|^FATAL:", result.stdout, re.M):
        raise RuntimeError(f"Godot failed: {args}")


def check_project(checkout):
    godot(["--editor", "--import"], checkout)
    godot(["--quit-after", "10"], checkout)
    for test in sorted((checkout / "tests").rglob("*_test.gd")):
        godot(["--script", str(test.relative_to(checkout))], checkout)


def stamp_version(checkout, code):
    version = f"0.1.{code}"
    project = checkout / "project.godot"
    project_settings, count = re.subn(
        r'^config/version="[^"]+"$', f'config/version="{version}"', project.read_text(), flags=re.M
    )
    if count != 1:
        raise ValueError("Expected one config/version in project.godot")
    project.write_text(project_settings)

    presets = checkout / "export_presets.cfg"
    settings = presets.read_text()
    for pattern, replacement in (
        (r"^(version/code)=\d+$", str(code)),
        (r'^(version/name)="[^"]+"$', f'"{version}"'),
        (r'^(application/short_version)="[^"]+"$', f'"{version}"'),
        (r'^(application/version)="[^"]+"$', f'"{version}"'),
    ):
        settings, count = re.subn(pattern, lambda match: f"{match[1]}={replacement}", settings, flags=re.M)
        if count != 1:
            raise ValueError(f"Expected one export version setting matching {pattern}")
    presets.write_text(settings)
    return version


def make_release(checkout, destination, code):
    version = stamp_version(checkout, code)
    check_project(checkout)
    destination.mkdir()
    apk = destination / "SailingGame-Android.apk"
    mac = destination / "SailingGame-macOS.zip"
    linux = destination / "SailingGame.x86_64"
    windows = destination / "SailingGame.exe"
    for preset, file in (("Android", apk), ("Linux", linux), ("Windows", windows), ("macOS", mac)):
        godot(["--export-release", preset, file], checkout, signing=preset == "Android")
        if not file.is_file() or file.stat().st_size == 0:
            raise RuntimeError(f"Missing or empty {preset} export")

    android_tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.1.0"
    run([android_tools / "apksigner", "verify", apk], checkout)
    badging = subprocess.check_output([android_tools / "aapt", "dump", "badging", apk], text=True)
    package = re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", badging, re.M)
    if not package or package.groups() != ("dev.maccam912.sailinggame", str(code), version):
        raise RuntimeError("Unexpected Android package ID or version")

    for sidecar in destination.glob("*.idsig"):
        sidecar.unlink()
    linux.chmod(0o755)
    if sys.platform == "linux":
        godot(["--quit-after", "10"], destination, binary=linux)
    with zipfile.ZipFile(mac) as archive:
        if archive.testzip() or not any(".app/Contents/MacOS/" in name and not name.endswith("/")
                                        for name in archive.namelist()):
            raise RuntimeError("Invalid macOS app archive")
    with zipfile.ZipFile(destination / "SailingGame-Windows-x64.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        archive.write(windows, windows.name)
    with tarfile.open(destination / "SailingGame-Linux-x64.tar.gz", "w:gz") as archive:
        archive.add(linux, arcname=linux.name)
    linux.unlink()
    windows.unlink()

    checksums = []
    for file in sorted(destination.iterdir()):
        with file.open("rb") as stream:
            checksums.append(f"{hashlib.file_digest(stream, 'sha256').hexdigest()}  {file.name}")
    (destination / "SHA256SUMS.txt").write_text("\n".join(checksums) + "\n")


def pushed_revisions(workspace):
    head = os.environ["GITHUB_SHA"]
    if os.environ["GITHUB_EVENT_NAME"] != "push":
        return [head]
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    before = event["before"]
    revision_range = head
    if before != "0" * 40:
        if subprocess.run(["git", "cat-file", "-e", before], cwd=workspace, capture_output=True).returncode:
            run(["git", "fetch", "--no-tags", "origin", before], workspace)
        revision_range = f"{before}..{head}"
    return subprocess.check_output(
        ["git", "rev-list", "--topo-order", "--reverse", revision_range], cwd=workspace, text=True
    ).splitlines() or [head]


def release_push(workspace):
    revisions = pushed_revisions(workspace)
    # Reserve 1,000 version codes per run. A rerun retains the same run number.
    base = int(os.environ["GITHUB_RUN_NUMBER"]) * 1000
    if len(revisions) > 1000 or not 0 < base <= 2_100_000_000 - len(revisions):
        raise ValueError("Push exceeded the release version numbering range")

    releases = workspace / "build" / "releases"
    releases.mkdir(parents=True, exist_ok=True)
    failed = False
    for position, sha in enumerate(revisions, start=1):
        code = base + position
        print(f"::group::Export v0.1.{code} ({sha})", flush=True)
        with tempfile.TemporaryDirectory(dir=os.environ["RUNNER_TEMP"]) as temp:
            checkout = Path(temp) / "checkout"
            package = Path(temp) / "package"
            try:
                subprocess.run(
                    ["git", "worktree", "add", "--detach", checkout, sha],
                    cwd=workspace, env={**os.environ, "GIT_LFS_SKIP_SMUDGE": "1"}, check=True,
                )
                run(["git", "lfs", "pull", "origin"], checkout)
                run(["git", "lfs", "fsck"], checkout)
                make_release(checkout, package, code)
                package.rename(releases / f"{code}-{sha}")
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                print(f"::error::Export failed for {sha}: {error}", flush=True)
                failed = True
            finally:
                if checkout.exists():
                    run(["git", "worktree", "remove", "--force", checkout], workspace)
                print("::endgroup::", flush=True)
    return int(failed)


if __name__ == "__main__":
    if sys.argv[1:] == ["check"]:
        check_project(Path.cwd())
    elif sys.argv[1:] == ["release"]:
        sys.exit(release_push(Path.cwd()))
    else:
        sys.exit("Usage: build.py {check,release}")
