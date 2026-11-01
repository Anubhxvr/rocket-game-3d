#!/usr/bin/env python3
"""Resume or wait for the local tanker test, then run its earned-fuel Mars leg.

This is a local test runner, not cloud execution or a scheduled Codex continuation.
The OS exit notification avoids repeatedly polling the long-running simulator.
"""
import argparse
import fcntl
import os
from pathlib import Path
import select
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def wait_for_exit(pid: int, timeout: float = 21600) -> None:
    if hasattr(select, "kqueue"):
        queue = select.kqueue()
        try:
            event = select.kevent(pid, filter=select.KQ_FILTER_PROC,
                                 flags=select.KQ_EV_ADD | select.KQ_EV_ONESHOT,
                                 fflags=select.KQ_NOTE_EXIT)
            try:
                finished = queue.control([event], 1, timeout)
            except ProcessLookupError:
                return
            if not finished:
                raise TimeoutError("Tanker validation did not finish within the bounded wait")
        finally:
            queue.close()
    elif hasattr(os, "pidfd_open"):
        try:
            descriptor = os.pidfd_open(pid)
        except ProcessLookupError:
            return
        try:
            if not select.select([descriptor], [], [], timeout)[0]:
                raise TimeoutError("Tanker validation did not finish within the bounded wait")
        finally:
            os.close(descriptor)
    else:
        raise RuntimeError("No supported process-exit notification on this host")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wait-for-pid", type=int)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--resume-logistics", action="store_true",
                        help="Resume the saved real-launch fleet, then run the earned Mars leg")
    args = parser.parse_args()
    if args.self_test:
        with subprocess.Popen([sys.executable, "-c", "import time; time.sleep(0.2)"]) as child:
            wait_for_exit(child.pid, 5)
            assert child.wait(timeout=1) == 0
        print("LOCAL PROCESS NOTIFICATION PASS", flush=True)
        return 0
    if bool(args.wait_for_pid) == bool(args.resume_logistics):
        parser.error("choose exactly one of --wait-for-pid or --resume-logistics")
    # Hold the advisory lock for the whole chain, including the child simulators.
    with (ROOT / "docs/validation/earned-journey.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("Another earned expedition runner is already active")
        if args.resume_logistics:
            processes = subprocess.run(["ps", "-axo", "command="], text=True,
                                       capture_output=True, check=True).stdout
            if any("godot" in line.lower() and "tests/campaign_tanker_logistics.gd" in line
                   for line in processes.splitlines()):
                raise RuntimeError("Tanker simulation already active; attach with --wait-for-pid")
            if not (ROOT / "docs/validation/tanker-logistics-checkpoint.json").is_file():
                raise RuntimeError("No tanker checkpoint; refusing to start a replacement campaign")
            command = ["godot", "--headless", "--fixed-fps", "60", "--disable-render-loop",
                       "--path", str(ROOT), "--script", "tests/campaign_tanker_logistics.gd",
                       "--", "--resume"]
            print("Resuming saved actual-launch tanker fleet", flush=True)
            with (ROOT / "docs/validation/tanker-logistics.log").open("w") as output:
                result = subprocess.run(command, cwd=ROOT, stdout=output,
                                        stderr=subprocess.STDOUT, check=False, timeout=21600)
            if result.returncode != 0:
                print("Tanker process failed; Mars leg not started", flush=True)
                return 1
        else:
            command = subprocess.run(["ps", "-p", str(args.wait_for_pid), "-o", "command="],
                                     text=True, capture_output=True, check=False).stdout
            if "tests/campaign_tanker_logistics.gd" not in command:
                raise RuntimeError("PID does not identify the existing tanker validation")
            print(f"Waiting for local tanker process {args.wait_for_pid}", flush=True)
            wait_for_exit(args.wait_for_pid)
        log = (ROOT / "docs/validation/tanker-logistics.log").read_text()
        if "TANKER LOGISTICS PASS" not in log or any(token in log for token in ("ERROR:", "FAIL", "leaked")):
            print("Tanker validation did not pass cleanly; Mars leg not started", flush=True)
            return 1
        destination = ROOT / "docs/validation/continuous-mars-expedition.log"
        command = ["godot", "--headless", "--fixed-fps", "60", "--disable-render-loop",
                   "--path", str(ROOT), "--script", "tests/campaign_mars_expedition.gd", "--", "--resume"]
        print("Tanker validation passed; starting continuous earned-fuel Mars leg", flush=True)
        with destination.open("w") as output:
            result = subprocess.run(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT,
                                    check=False, timeout=21600)
        log = destination.read_text()
        clean = result.returncode == 0 and "CONTINUOUS EARTH–MARS PASS" in log and "ERROR:" not in log
        print("EARNED MARS SURFACE MILESTONE " +
              ("PASS; Mars tanker delivery and Earth return remain pending" if clean else
               "FAIL; inspect the saved leg checkpoint/log"), flush=True)
        return 0 if clean else 1


if __name__ == "__main__":
    sys.exit(main())
