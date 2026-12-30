import json
import os
import subprocess
import sys
import time
from pathlib import Path

PHASES = {"running": "使用中", "booting": "起動中", "stopping": "終了中",
          "waiting": "端末の停止待ち", "queued": "順番待ち", "unknown": "確認中"}


def thread_names():
    index = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "session_index.jsonl"
    names = {}
    try:
        with index.open() as stream:
            for line in stream:
                try:
                    entry = json.loads(line)
                    names[entry["id"]] = entry["thread_name"]
                except (ValueError, KeyError, TypeError):
                    continue
    except OSError:
        pass
    return names


def participants(directory, inventory):
    lock = directory / "session.lock"
    if not lock.exists():
        return []
    result = subprocess.run(["lsof", "-t", str(lock)], text=True, capture_output=True, timeout=10)
    if result.returncode and (result.returncode != 1 or result.stderr):
        raise RuntimeError("ロックを使用中のプロセスを確認できません")
    rows = []
    for pid in result.stdout.split():
        try:
            row = json.loads((directory / f"{pid}.json").read_text())
        except (OSError, ValueError):
            row = {"phase": "unknown", "target": "端末不明", "thread": "", "since": time.time()}
        if row["phase"] == "legacy":
            active = any(d["state"] == "Booted" and d["udid"] == row["target"] for d in inventory)
            child = subprocess.run(["pgrep", "-P", pid], capture_output=True, timeout=5)
            row["phase"] = "running" if active and child.returncode == 0 else "queued"
            row["estimated"] = True
        rows.append(dict(row, pid=pid))
    return rows


def duration(seconds):
    minutes, seconds = divmod(max(0, int(seconds)), 60)
    hours, minutes = divmod(minutes, 60)
    return f"{hours:02}:{minutes:02}:{seconds:02}"


def clean(text):
    return "".join(c if c.isprintable() else " " for c in text)


def render(rows, inventory, names, now):
    targets = {d["udid"]: d["name"] for d in inventory}
    active = [d["name"] for d in inventory if d["state"] != "Shutdown"]
    lines = [f"iOS Simulator   {time.strftime('%H:%M:%S', time.localtime(now))}",
             "起動中の端末   " + (clean("、".join(active)) or "なし")]
    for title, phases in [("使用中", {"running", "booting", "stopping"}),
                          ("待機中", {"waiting", "queued"}), ("状態不明", {"unknown"})]:
        group = [r for r in rows if r["phase"] in phases]
        if not group and title == "状態不明":
            continue
        lines.append(f"\n{title}  {len(group)}件")
        for row in sorted(group, key=lambda r: r["since"]):
            thread = row["thread"]
            name = names.get(thread) or thread or "セッション名不明"
            if thread and name != thread:
                name += "  " + thread[:8]
            target = targets.get(row["target"], row["target"])
            start = row.get("changed", row["since"]) if title == "使用中" else row["since"]
            elapsed = duration(now - start) if row["phase"] != "unknown" else "—"
            if row.get("estimated"):
                elapsed += "（推定）"
            lines.append(f'  {clean(name)}')
            lines.append(f'    {PHASES[row["phase"]]}  {elapsed}  {clean(target)}  PID {row["pid"]}')
    if active and not any(r["phase"] in {"running", "booting", "stopping"} for r in rows):
        lines.append("\n端末の使用者を特定できません。手動起動や旧版の可能性があります。")
    return "\n".join(lines)


def show(directory, devices, watch=False):
    try:
        while True:
            try:
                inventory = devices()
                text = render(participants(directory, inventory), inventory, thread_names(), time.time())
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
                if not watch:
                    raise SystemExit(f"取得できませんでした（{error}）") from error
                text = f"再取得を待っています（{error}）"
            if watch and (sys.stdout.isatty() or os.environ.get("SIMULATOR_STATUS_TTY") == "1"):
                print("\033[2J\033[H", end="")
            print(text, flush=True)
            if not watch:
                return
            print("\n5秒ごとに更新   Ctrl+C で表示を終了", flush=True)
            time.sleep(5)
    except KeyboardInterrupt:
        return
