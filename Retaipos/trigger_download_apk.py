#!/usr/bin/env python3
"""Trigger a GitHub-hosted Retail POS APK build and download its artifact."""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

DEFAULT_REPOSITORY = "mervinagustino/retail-pos-apk-builder"
FLAVORS = ("owner", "admin", "customer", "all")


def run(command: list[str], *, capture: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        command,
        check=False,
        text=True,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.PIPE if capture else None,
    )


def output(command: list[str]) -> str:
    result = run(command, capture=True)
    if result.returncode:
        detail = (result.stderr or result.stdout or "").strip()
        raise RuntimeError(detail or f"Command failed: {' '.join(command)}")
    return (result.stdout or "").strip()


def get_runs(repo: str) -> list[dict[str, object]]:
    raw = output([
        "gh", "run", "list", "--repo", repo,
        "--workflow", "build-apk.yml", "--limit", "20",
        "--json", "databaseId,event,status,headBranch",
    ])
    return json.loads(raw)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=DEFAULT_REPOSITORY)
    parser.add_argument("--flavor", choices=FLAVORS, default="owner")
    parser.add_argument("--timeout-minutes", type=int, default=110)
    args = parser.parse_args()

    if shutil.which("gh") is None:
        print("Hindi makita ang GitHub CLI (gh). I-install ito at mag-login gamit ang `gh auth login`.")
        return 2
    if shutil.which("git") is None:
        print("Hindi makita ang Git. I-install ang Git for Windows bago magpatuloy.")
        return 2
    try:
        run(["gh", "auth", "status"], capture=True)
        repo = output(["gh", "repo", "view", args.repo, "--json", "nameWithOwner", "--jq", ".nameWithOwner"])
        current = get_runs(repo)
        previous_ids = [int(item["databaseId"]) for item in current if item.get("databaseId")]
        previous_max = max(previous_ids, default=0)

        print(f"Pinapasimulan ang cloud build para sa {args.flavor} APK sa {repo}...")
        dispatch = run([
            "gh", "workflow", "run", "build-apk.yml",
            "--repo", repo,
            "--ref", "main",
            "-f", f"flavor={args.flavor}",
        ])
        if dispatch.returncode:
            print("Hindi na-trigger ang workflow. Tingnan kung may access ang GitHub account at naka-enable ang Actions.")
            return dispatch.returncode

        deadline = time.monotonic() + args.timeout_minutes * 60
        run_id: int | None = None
        while time.monotonic() < deadline:
            for item in get_runs(repo):
                candidate = int(item.get("databaseId", 0))
                if (
                    candidate > previous_max
                    and item.get("event") == "workflow_dispatch"
                    and item.get("headBranch") == "main"
                ):
                    run_id = candidate
                    break
            if run_id is not None:
                break
            time.sleep(5)
        if run_id is None:
            print("Hindi lumitaw ang bagong build run sa itinakdang oras.")
            return 1

        print(f"GitHub Actions run #{run_id}. Naghihintay habang nagbu-build sa cloud...")
        watched = run(["gh", "run", "watch", str(run_id), "--repo", repo, "--exit-status"])
        if watched.returncode:
            print("Nabigo ang cloud build. Mga failed log:")
            run(["gh", "run", "view", str(run_id), "--repo", repo, "--log-failed"])
            return watched.returncode

        destination = Path.home() / "Downloads" / "RetailPOS_APKs" / str(run_id)
        destination.mkdir(parents=True, exist_ok=True)
        artifact = f"retail-pos-{args.flavor}-apk"
        download = run([
            "gh", "run", "download", str(run_id),
            "--repo", repo,
            "--name", artifact,
            "--dir", str(destination),
        ])
        if download.returncode:
            print("Tapos ang build pero hindi na-download ang artifact.")
            return download.returncode

        apks = sorted(destination.rglob("*.apk"))
        if not apks:
            print(f"Na-download ang artifact pero walang APK sa {destination}")
            return 1
        print("Na-download na ang APK:")
        for apk in apks:
            print(f"  {apk}")

        if args.flavor == "owner":
            install = input("I-install ngayon ang Owner APK sa nakakonektang Android device? [y/N]: ").strip().lower()
            if install == "y":
                adb = shutil.which("adb")
                if adb is None:
                    print("Walang adb sa PATH. I-install nang manu-mano ang APK mula sa Downloads folder.")
                else:
                    run([adb, "devices"])
                    result = run([adb, "install", "-r", str(apks[0])])
                    if result.returncode:
                        print("Hindi na-install. Tiyaking nakakonekta at awtorisado ang device, at naka-enable ang USB debugging.")
                        return result.returncode
                    print("Na-install ang Owner APK.")
        return 0
    except (RuntimeError, json.JSONDecodeError) as exc:
        print(f"Error: {exc}")
        return 1
    except KeyboardInterrupt:
        print("Kinansela ang paghihintay. Maaaring nagpatuloy pa rin ang cloud build sa GitHub.")
        return 130


if __name__ == "__main__":
    sys.exit(main())
