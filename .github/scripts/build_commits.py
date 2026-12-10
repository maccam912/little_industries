"""Test each pushed commit, then package the ones that passed as signed APKs."""
import json
import os
import re
import subprocess
import sys
from hashlib import sha256
from pathlib import Path


def run(args, cwd):
    subprocess.run([str(x) for x in args], cwd=cwd, check=True)


def version_code(index):
    # Monotonic across runs: later workflow runs always sort above earlier ones.
    code = int(os.environ["GITHUB_RUN_NUMBER"]) * 1000 + index
    if not 0 <= index < 1000 or not 0 < code <= 2_100_000_000:
        raise ValueError(f"Android version code out of range: {code}")
    return code


def stamp(checkout, code, version):
    presets = checkout / "export_presets.cfg"
    text = presets.read_text()
    text, codes = re.subn(r"(?m)^version/code=\d+$", f"version/code={code}", text)
    text, names = re.subn(r'(?m)^version/name="[^"]*"$', f'version/name="{version}"', text)
    if codes != 1 or names != 1:
        raise ValueError("Expected exactly one Android version code and name")
    presets.write_text(text)
    project = checkout / "project.godot"
    project.write_text(re.sub(r'(?m)^config/version="[^"]+"$', f'config/version="{version}"', project.read_text()))


def package(checkout, output, sha, index):
    output.mkdir(parents=True)
    code = version_code(index)
    version = f"0.1.{code}"
    stamp(checkout, code, version)
    apk = output / "LittleIndustries.apk"
    run([os.environ["GODOT_BIN"], "--headless", "--export-release", "Android", apk], checkout)
    if not apk.exists() or apk.stat().st_size < 100_000:
        raise ValueError("Incomplete Android export")
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.0.0"
    run([tools / "apksigner", "verify", "--verbose", apk], checkout)
    badging = subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True)
    identity = re.search(r"(?m)^package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'", badging)
    if identity is None or identity.groups() != ("dev.maccam912.littleindustries", str(code), version):
        raise ValueError("Unexpected APK package or version: " + (identity.group(0) if identity else "none"))
    if "application-debuggable" in badging:
        raise ValueError("Release APK is debuggable")
    stale = apk.with_suffix(".apk.idsig")
    if stale.exists():
        stale.unlink()
    (output / "VERSION").write_text(f"{version}\n{code}\n{sha}\n")
    digest = sha256(apk.read_bytes()).hexdigest()
    (output / "SHA256SUMS.txt").write_text(f"{digest}  {apk.name}\n")


def main():
    phase = sys.argv[1]
    workspace = Path.cwd()
    staging = Path(os.environ["RUNNER_TEMP"]) / "commit-builds"
    staging.mkdir(exist_ok=True)
    verified = staging / "tested"
    verified.mkdir(exist_ok=True)
    failed = []
    for commit in json.loads(os.environ["COMMIT_BATCH"]):
        sha = commit["sha"]
        checkout = staging / sha
        print(f"::group::{phase} {sha}", flush=True)
        try:
            if phase == "test":
                subprocess.run(["git", "worktree", "add", "--detach", checkout, sha],
                               cwd=workspace, env={**os.environ, "GIT_LFS_SKIP_SMUDGE": "1"}, check=True)
                run(["git", "lfs", "pull", "--include=", "--exclude=", "origin"], checkout)
                run(["bash", "tools/check.sh"], checkout)
                (verified / sha).touch()
            elif phase == "export" and (verified / sha).exists():
                output = staging / "packages" / sha
                package(checkout, output, sha, commit["index"])
                releases = workspace / "build" / "ci-releases"
                releases.mkdir(exist_ok=True, parents=True)
                output.rename(releases / sha)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"::error::{phase} failed for {sha}: {error}", flush=True)
            failed.append(sha)
        finally:
            print("::endgroup::", flush=True)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
