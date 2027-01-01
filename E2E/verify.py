import argparse
import json
import os
import re
import subprocess
from contextlib import nullcontext
from pathlib import Path

from testledger import core

from simulator import handle_termination, simulator

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / ".build" / "checks"
WEB = {"webkit", "chromium"}
NATIVE = {
    "hints": ["testDraftSurvivesRelaunchAndDefaultsToPrivate", "testLocalizedFlagChoiceAndAudience"],
    "publish": ["testDirectPublicAndDelete", "testPublicFromPrivateAndBack", "testWorldRevealsOnlyThePublishedSlotAndRelocksAfterWithdrawal",
                "testFlagChoiceBelongsToOnePostAndCanBeRemoved"],
    "moderation": ["testContactDetailsCanOnlyBeSavedPrivately", "testEditingRejectedCaptionReenablesPublicSubmission"],
    "history": ["testCalendarReopensEachAnswerOnItsWritingDay", "testCaptionPersistsAndDeletesInHistory",
                "testDraftIsSeparateFromSavedCaptions", "testMaximumTypeCanCorrectAndSaveCaption"],
    "showcase": ["testMaximumTypeCanCorrectAnOverlongPublicName", "testOptInShowcaseAndFirstReaction"],
    "settings": ["testFullDeletionExplainsWhatWillBeLostAndCanBeCanceled", "testAboutExplainsTimingAndHowToContactUs",
                 "testReaderStartsWithPublishedPostsAndErasureKeepsLocalAnswer"],
    "photos": ["testClearingPhotosPreservesPrivateCaptionAndDownloadsAgain", "testSharedPromptOpensTheRightPhotoAndStartsAPrivateReply",
               "testSharedEveningPhotoStaysPrivateAfterSaving", "testPhotoZoomAndSettings"],
    "sharing": ["testSharingStartsOnDeviceWithoutPublishing", "testPhotoSharingAndReturningToLatest"],
    "reader": ["testReadAndReactToInternationalPosts", "testHiddenPostsHaveTheirOwnWayBack",
               "testOptInShowcaseAndFirstReaction", "testReaderStartsWithPublishedPostsAndErasureKeepsLocalAnswer",
               "testSamePhotoOffersAnotherAnswerWithoutRevealingReactionCounts"],
    "languages": ["testLocalization", "testLocalizedFlagChoiceAndAudience"],
    "layout": ["testArabicCaptionKeepsInsetsAndOriginalText", "testMaximumTypeCanCorrectAndSaveCaption",
               "testSharedEveningPhotoStaysPrivateAfterSaving"],
}


def changed_paths(base):
    def paths(*args):
        data = subprocess.check_output(["git", *args], cwd=ROOT)
        return set(os.fsdecode(data).split("\0")) - {""}

    revision = subprocess.check_output(["git", "rev-parse", "--verify", "--end-of-options", base + "^{commit}"],
                                       cwd=ROOT, text=True).strip()
    return paths("diff", "--name-only", "--no-renames", "-z", revision, "--") | paths("ls-files", "-zo", "--exclude-standard")


SWIFT = {
    "hints": {"Compose", "PhotoHint", "OnDeviceHint", "HintReview", "HintButton", "TopicPhotos"},
    "ios": {"OnboardingView", "HitokotoApp", "Topic", "Compose", "TodayView", "Journal", "Notebook", "Participation"},
    "history": {"HistoryView", "HistoryCalendar", "HistoryMonth", "Journal", "Notebook"},
    "showcase": {"HistoryView", "Participation"},
    "publish": {"Compose", "Participation", "WorldAPI", "Notebook", "Timeline", "Journal", "WorldView", "CaptionModerator"},
    "moderation": {"Compose", "CaptionModerator", "WorldAPI"},
    "reader": {"WorldView", "TranslatedCaption", "Timeline"},
    "settings": {"SettingsView", "Reminders"},
    "photos": {"SettingsView", "Deck", "TopicPhotos", "Topic", "TodayView", "Style"},
    "sharing": {"SocialPost", "HitokotoApp", "Topic"},
    "languages": {"Localization"},
    "layout": {"Style", "AppFont"},
}


def select(paths):
    selected = set()
    for path in paths:
        if path.endswith(".md"):
            continue
        name = Path(path).stem
        if path in {"project.yml", "Hitokoto.xcodeproj/project.pbxproj", "Hitokoto/Info.plist",
                    "Hitokoto/Hitokoto.entitlements", "Hitokoto/Resources/PrivacyInfo.xcprivacy"}:
            selected.update(("ios", "sharing", "publish"))
        elif path in {"E2E/e2e.config.ts", "E2E/package-lock.json", "E2E/package.json"}:
            selected.update(("web", "ios"))
        elif path.startswith("E2E/tests/"):
            selected.update({"links.spec": ["web"], "captions.spec": ["ios"]}.get(name, ["web", "ios"]))
        elif path.startswith("HitokotoUITests/"):
            selected.add("xcui")
        elif path.startswith("Backend/") and not path.endswith(".test.mjs"):
            if path.startswith("Backend/public/topics/") or name == "photos.wrangler":
                selected.add("photos")
            if path.startswith(("Backend/alerts/", "Backend/public/privacy")) or name in {
                "pages", "prompt", "worker", "alert-route", "review-data", "wrangler",
                "review-access", "review-passkey", "report-alerts", "_headers"
            }:
                selected.add("web")
            if name in {"worker", "world", "validation", "rate-limit", "app-transaction", "wrangler", "package", "package-lock"}:
                selected.add("publish")
            if name in {"app-transaction", "world", "validation"}:
                selected.add("moderation")
        elif path.startswith("Hitokoto/"):
            if path.startswith("Hitokoto/Resources/Assets.xcassets/Guide"):
                selected.add("ios")
            if name in {"PhotoHints", "HintScenes"}:
                selected.add("hints")
            if ".lproj/" in path:
                selected.add("languages")
            if path.endswith(".swift"):
                selected.update(key for key, names in SWIFT.items() if name in names)
    return selected


def timings(path):
    if path.suffix == ".json":
        results = json.loads(path.read_text())["run"]["results"]
        return [(r["titlePath"][-1], a["durationMs"] / 1000) for r in results for a in r["attempts"]]
    return [(name, float(seconds)) for name, seconds in re.findall(
        r"Test Case '-\[HitokotoUITests\.\w+ (test\w+)\]' (?:passed|failed) \(([\d.]+) seconds\)", path.read_text())]


def ledger(logs):
    inventory = core.scan(ROOT / "HitokotoUITests")
    for file in inventory.files:
        file.path = "HitokotoUITests/" + file.path
    for path in sorted((ROOT / "E2E/tests").rglob("*.spec.ts")):
        file, = core.scan(path).files
        file.path = str(path.relative_to(ROOT))
        file.framework = "e2e"
        inventory.files.append(file)
    names = {case.name for case in inventory.cases}
    if len(names) != len(inventory.cases):
        raise SystemExit("Use unique test names so timings are unambiguous")
    missing = {name for tests in NATIVE.values() for name in tests} - names
    if missing:
        raise SystemExit(f"Unknown XCUITests: {sorted(missing)}")
    samples = []
    for path in logs:
        rows = timings(path)
        if not rows:
            raise SystemExit(f"No E2E timings in {path}")
        if any(name not in names for name, _ in rows):
            raise SystemExit(f"Unknown test in {path}")
        samples.extend(rows)
    ranked = core.attach_timings(inventory, samples)
    report = core.build_report(inventory, ranked)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    report_file = "timings.md" if logs else "testledger.md"
    (OUTPUT / report_file).write_text(core.render_markdown(report))
    summary = report["summary"]
    print(f"E2E {summary['e2e_cases']} 件 / 固定待ち {summary['sleeps']} 件 / 計測 {len(samples)} 件")
    errors = core.check_budget(inventory, ranked, json.loads((ROOT / "testledger.json").read_text()))
    if errors:
        raise SystemExit("\n".join(errors))
    return {case.name for case in inventory.cases if case.framework == "xcuitest"}


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def check_control_icons():
    standard = re.compile(r"\b(?:systemName|systemImage)\s*:")
    for path in (ROOT / "Hitokoto").rglob("*.swift"):
        source = path.read_text()
        if match := standard.search(source):
            number = source.count("\n", 0, match.start()) + 1
            raise SystemExit(f"{path.relative_to(ROOT)}:{number}: 操作アイコンは Design/Controls.py の素材を使ってください")


def test_device(selected):
    if not selected.intersection({"ios", "xcui", *NATIVE}):
        return nullcontext()
    sim = os.environ.get("HITOKOTO_SIMULATOR", "Hitokoto-Preview-E2E")
    if not re.fullmatch(r"Hitokoto-Preview-E2E(-[a-zA-Z0-9]+)?", sim):
        raise SystemExit("Use a dedicated E2E simulator")
    if os.environ.get("HITOKOTO_BASE", "http://127.0.0.1:8797") != "http://127.0.0.1:8797":
        raise SystemExit("iOS builds use port 8797. Check the local Worker before starting.")
    return simulator(sim)


def execute(selected, xcui, udid):
    targets = WEB.copy() if "web" in selected else set()
    if "ios" in selected:
        targets.add("ios")
    native = sorted({test for key in selected for test in NATIVE.get(key, [])})
    logs = []
    if udid:
        build = ["-scheme", "Hitokoto", "-destination", "platform=iOS Simulator,id=" + udid,
                 "-derivedDataPath", ".build/E2E", "-configuration", "Debug",
                 "SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG HITOKOTO_LOCAL_WORLD"]
        run("xcodebuild", "build-for-testing", *build)
    if "ios" in selected:
        run("xcrun", "simctl", "install", udid, ".build/E2E/Build/Products/Debug-iphonesimulator/Hitokoto.app")
    if targets:
        run("npm", "--prefix", "E2E", "run", "test:e2e", "--", "--target", ",".join(sorted(targets)))
        report = ROOT / "E2E/.e2e/report.json"
        results = json.loads(report.read_text())["run"]["results"]
        passed = {r["targetId"] for r in results if r["status"] == "passed"}
        if any(r["selected"] and r["status"] != "passed" for r in results):
            raise SystemExit("Selected E2E tests did not all pass")
        if targets - passed:
            raise SystemExit(f"No passing tests for {targets - passed}")
        logs.append(report)
    if native or "xcui" in selected:
        filters = [] if "xcui" in selected else ["-only-testing:HitokotoUITests/PlayTests/" + t for t in native]
        log = OUTPUT / "xcode.log"
        print("Xcode の結果", log, flush=True)
        with log.open("w") as stream:
            subprocess.run(["xcodebuild", "test-without-building", *build, "-parallel-testing-enabled", "NO", *filters],
                           cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, check=True)
        completed = {name for name, _ in timings(log)}
        expected = xcui - {"testNotificationOpensItsPhotoFromHomeScreen", "testPhotoRemindersReconcileAndStop"} if "xcui" in selected else set(native)
        if not completed or expected - completed or "skipped (" in log.read_text():
            raise SystemExit("Check missing or skipped tests in " + str(log))
        logs.append(log)
    if logs:
        ledger(logs)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", default="HEAD")
    parser.add_argument("--plan", action="store_true")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--report", type=Path, nargs="+")
    args = parser.parse_args()
    if args.report:
        ledger(args.report)
        return
    xcui = ledger([])
    check_control_icons()
    selected = {"web", "ios", "xcui"} if args.all else select(changed_paths(args.base))
    print("実行するE2E", ", ".join(sorted(selected)) or "なし", flush=True)
    if "xcui" not in selected:
        for group in sorted(selected & NATIVE.keys()):
            print("  ", *NATIVE[group])
    if not args.plan:
        run("node", "tools/check-localizations.mjs")
        if selected:
            with test_device(selected) as udid:
                execute(selected, xcui, udid)


if __name__ == "__main__":
    handle_termination()
    main()
