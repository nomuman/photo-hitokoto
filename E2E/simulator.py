import fcntl
import json
import os
import signal
import subprocess
import sys
import time
from contextlib import contextmanager
from pathlib import Path


def devices():
    data = subprocess.check_output(["xcrun", "simctl", "list", "devices", "--json"])
    return [d for group in json.loads(data)["devices"].values() for d in group]


def wait_for_device(target):
    previous = None
    while True:
        inventory = devices()
        matches = [d for d in inventory if d.get("isAvailable") and target in (d["name"], d["udid"])]
        if len(matches) != 1:
            raise SystemExit(f"利用可能な端末を1台に特定できません。名前またはUDIDを確認してください（{target}）")
        active = [d["name"] for d in inventory if d["state"] != "Shutdown"]
        if not active:
            return matches[0]["udid"]
        if active != previous:
            print("シミュレーターの停止を待っています", ", ".join(active), file=sys.stderr, flush=True)
            previous = active
        time.sleep(5)


@contextmanager
def simulator(target):
    directory = Path.home() / "Library" / "Application Support" / "SimulatorLock"
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / "session.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("別のセッションがシミュレーターを使用中です。終了を待っています", file=sys.stderr, flush=True)
            fcntl.flock(lock, fcntl.LOCK_EX)
        udid = wait_for_device(target)
        subprocess.run(["xcrun", "simctl", "boot", udid], check=True)
        try:
            subprocess.run(["xcrun", "simctl", "bootstatus", udid], check=True)
            yield udid
        finally:
            if any(d["udid"] == udid and d["state"] != "Shutdown" for d in devices()):
                subprocess.run(["xcrun", "simctl", "shutdown", udid], check=True)


def terminate(signum, frame):
    raise SystemExit(128 + signum)


def handle_termination():
    signal.signal(signal.SIGTERM, terminate)
    signal.signal(signal.SIGHUP, terminate)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        raise SystemExit("Usage: python3 simulator.py <name-or-udid> <command> [args...]")
    handle_termination()
    with simulator(sys.argv[1]) as device:
        result = subprocess.run(sys.argv[2:], env={**os.environ, "SIMULATOR_UDID": device})
        sys.exit(result.returncode if result.returncode >= 0 else 128 - result.returncode)
