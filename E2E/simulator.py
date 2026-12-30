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


def lock_directory():
    return Path.home() / "Library" / "Application Support" / "SimulatorLock"


@contextmanager
def session_status(directory, target):
    path = directory / f"{os.getpid()}.json"
    pending = path.with_suffix(".tmp")
    record = {"target": target, "thread": os.environ.get("CODEX_THREAD_ID", ""), "since": time.time()}

    def update(phase):
        record.update(phase=phase, changed=time.time())
        try:
            with open(pending, "w", opener=lambda name, flags: os.open(name, flags, 0o600)) as stream:
                json.dump(record, stream)
            pending.replace(path)
        except OSError as error:
            print(f"状態を保存できません（{error}）", file=sys.stderr)

    try:
        update("queued")
        yield update
    finally:
        path.unlink(missing_ok=True)
        pending.unlink(missing_ok=True)


@contextmanager
def simulator(target):
    directory = lock_directory()
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / "session.lock").open("a") as lock, session_status(directory, target) as update:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("別のセッションがシミュレーターを使用中です。終了を待っています", file=sys.stderr, flush=True)
            fcntl.flock(lock, fcntl.LOCK_EX)
        update("waiting")
        udid = wait_for_device(target)
        update("booting")
        subprocess.run(["xcrun", "simctl", "boot", udid], check=True)
        try:
            subprocess.run(["xcrun", "simctl", "bootstatus", udid], check=True)
            update("running")
            yield udid
        finally:
            update("stopping")
            if any(d["udid"] == udid and d["state"] != "Shutdown" for d in devices()):
                subprocess.run(["xcrun", "simctl", "shutdown", udid], check=True)


def terminate(signum, frame):
    raise SystemExit(128 + signum)


def handle_termination():
    signal.signal(signal.SIGTERM, terminate)
    signal.signal(signal.SIGHUP, terminate)


if __name__ == "__main__":
    if sys.argv[1:] in (["--status"], ["--watch"]):
        from simulator_status import show
        show(lock_directory(), devices, watch=sys.argv[1] == "--watch")
        sys.exit(0)
    if len(sys.argv) < 3:
        raise SystemExit("Usage: python3 simulator.py --status | --watch | <name-or-udid> <command> [args...]")
    handle_termination()
    with simulator(sys.argv[1]) as device:
        result = subprocess.run(sys.argv[2:], env={**os.environ, "SIMULATOR_UDID": device})
        sys.exit(result.returncode if result.returncode >= 0 else 128 - result.returncode)
