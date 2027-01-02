#!/usr/bin/env python3
"""Run EndlessBlade headless tests with a debug-capable Godot 4.8 after asset import."""

import argparse
from collections import deque
from concurrent.futures import ThreadPoolExecutor, as_completed
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"
REPLAYS = {"test_play_loop.gd", "test_blade_response.gd", "test_element_exchange.gd",
           "test_sword_forms.gd", "test_cut_flow.gd", "test_counter_rush.gd", "test_duel_camera.gd",
           "test_duel_performance.gd", "test_arm_motion.gd", "test_motion_library.gd",
           "test_titan_stroke.gd", "test_parry_input.gd",
           "test_campaign.gd", "test_journey_fx.gd", "test_training.gd", "test_title_screen.gd"}
# These only capture frames when given a directory after "--".
OPTIONAL_CAPTURE = {"test_player_actions.gd", "test_blade_response.gd", "test_cut_flow.gd", "test_counter_rush.gd"}
EXTENDS = re.compile(r"""^extends[ \t]+(SceneTree\b|["']([^"']+\.gd)["'])""", re.M)
CAPTURE = re.compile(r"""RenderingServer\.frame_post_draw|DisplayServer\.get_name\(\)\s*==\s*["']headless["']""")
ERROR = re.compile(r"\bERROR\b|^FAIL:|\b[1-9]\d*\s*(?:failed\b|项?失败)")
SUMMARY = re.compile(r"(\d+)\s*(?:(?:checks|passed),\s*0 failed|项(?:检查|通过)，0\s*项?失败|/\1 checks passed)")


def headless_tree(path: Path) -> bool:
    """Follow script inheritance, excluding RefCounted cases owned by run_tests."""
    seen = set()
    while path.is_file() and path not in seen:
        seen.add(path)
        source = path.read_text(encoding="utf-8-sig")
        if path.name not in OPTIONAL_CAPTURE and CAPTURE.search(source):
            return False
        base = EXTENDS.search(source)
        if not base:
            return False
        if base[1] == "SceneTree":
            return True
        parent = base[2]
        path = (ROOT / parent[6:] if parent.startswith("res://") else path.parent / parent).resolve()
    return False


def run_test(godot: str, script: str, fps: int, timeout: int, logs: Path) -> tuple[bool, int, str]:
    log = logs / f"{Path(script).stem}-{fps}.log"
    command = [godot, "--headless", "--path", str(ROOT), "--fixed-fps", str(fps),
               "--script", f"res://tests/{script}"]
    problem = ""
    # Keep user:// data and the engine's own logs separate for every process.
    with tempfile.TemporaryDirectory(prefix="eb-home-") as home, log.open("wb") as output:
        env = os.environ.copy()
        env.update(dict.fromkeys(("HOME", "CFFIXED_USER_HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME",
                                  "XDG_CACHE_HOME", "APPDATA", "LOCALAPPDATA", "USERPROFILE"), home))
        try:
            proc = subprocess.run(command, cwd=ROOT, env=env, timeout=timeout,
                                  stdout=output, stderr=subprocess.STDOUT)
            if proc.returncode:
                problem = f"exit {proc.returncode}"
        except subprocess.TimeoutExpired:
            problem = f"timeout after {timeout}s"

    # Godot can exit 0 after a SCRIPT ERROR followed by a passing summary.
    tail = deque(maxlen=2)
    error = warning = ""
    checks = 0
    with log.open(encoding="utf-8", errors="replace") as stream:
        for raw in stream:
            line = re.sub(r"\x1b\[[0-9;]*m", "", raw).strip()
            if ERROR.search(line):
                error = error or line
            elif match := SUMMARY.search(line):
                checks = int(match[1])
                tail.append(line)
            elif line.startswith("WARNING:"):
                warning = warning or line
            elif line.strip("=") and not line.startswith(("at:", "Godot Engine ")):
                tail.append(line)
    if not (checks or error or problem):
        problem = "missing test summary"
    details = " | ".join(filter(None, (problem, error, *tail, warning)))
    return not (problem or error), checks, details


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="list suites and frame rates without launching Godot")
    parser.add_argument("--godot", default="godot", help="Godot executable name or path (default: godot)")
    parser.add_argument("--jobs", type=int, default=3, help="parallel processes (default: 3)")
    parser.add_argument("--timeout", type=int, default=600, help="seconds per run (default: 600)")
    parser.add_argument("--log-dir", type=Path, help="keep logs here (default: a new temporary directory)")
    parser.add_argument("--no-replays", action="store_true", help="skip extra 30/120 fps replays")
    args = parser.parse_args()
    if args.jobs < 1 or args.timeout < 1:
        parser.error("--jobs and --timeout must be positive")

    scripts = ["run_tests.gd"] + [p.name for p in sorted(TESTS.glob("test_*.gd")) if headless_tree(p)]
    replays = [] if args.no_replays else [s for s in scripts if s in REPLAYS]
    runs = [(s, 60) for s in scripts] + [(s, fps) for fps in (30, 120) for s in replays]
    extra = len(runs) - len(scripts)
    print(f"{len(scripts)} suites at 60 fps + {extra} replays ({len(runs)} runs)")
    if args.list:
        for script in scripts:
            rates = "60, 30, 120" if script in replays else "60"
            print(f"res://tests/{script}  [{rates} fps]")
        return 0

    godot = shutil.which(os.path.expanduser(args.godot))
    if not godot:
        parser.error(f"Godot executable not found: {args.godot}")
    godot = os.path.abspath(godot)
    logs = args.log_dir.expanduser().resolve() if args.log_dir else Path(tempfile.mkdtemp(prefix="eb-verify-"))
    logs.mkdir(parents=True, exist_ok=True)
    print(f"Logs: {logs}", flush=True)

    start = time.monotonic()
    failed = set()
    failed_replays = 0
    checks = 0
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        pending = {pool.submit(run_test, godot, s, fps, args.timeout, logs): (s, fps) for s, fps in runs}
        for future in as_completed(pending):
            script, fps = pending[future]
            try:
                ok, count, details = future.result()
            except OSError as exc:
                ok, count, details = False, 0, str(exc)
            if ok and fps == 60:
                checks += count
            if not ok:
                failed.add(script)
                if fps != 60:
                    failed_replays += 1
            print(f"[{'PASS' if ok else 'FAIL'}] {script} @ {fps} fps  {details}", flush=True)

    summary = f"{len(scripts) - len(failed)}/{len(scripts)} suites passed, {checks:,} baseline checks passed"
    if extra:
        summary += f", {extra - failed_replays}/{extra} replays passed"
    print(f"{summary} in {time.monotonic() - start:.1f}s")
    return int(bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())
