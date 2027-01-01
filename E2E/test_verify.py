import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import verify


class SelectionTests(unittest.TestCase):
    def test_routine_edits_do_not_run_e2e(self):
        paths = ["README.md", "E2E/README.md", "Design/preview.png", "Backend/world.test.mjs",
                 "HitokotoTests/ParticipationTests.swift", "Hitokoto/Resources/Assets.xcassets/icon.png"]
        self.assertEqual(verify.select(paths), set())

    def test_hint_changes_check_drafts_and_languages(self):
        self.assertEqual(verify.select(["Hitokoto/Resources/HintScenes.json"]), {"hints"})
        self.assertEqual(verify.select(["Hitokoto/Resources/ja.lproj/PhotoHints.strings"]), {"hints", "languages"})
        for name in ("Services/PhotoHint", "Services/OnDeviceHint", "Services/HintReview", "Views/HintButton", "Services/TopicPhotos", "Views/Compose"):
            self.assertIn("hints", verify.select([f"Hitokoto/{name}.swift"]))

    def test_onboarding(self):
        for path in ["Hitokoto/Views/OnboardingView.swift",
                     "Hitokoto/Resources/Assets.xcassets/GuideMusic.dataset/Coast.m4a",
                     "Hitokoto/Resources/Assets.xcassets/GuideDog.imageset/GuideDog.jpg"]:
            self.assertEqual(verify.select([path]), {"ios"})

    def test_public_and_private_paths(self):
        self.assertEqual(verify.select(["Hitokoto/Views/Compose.swift"]), {"ios", "publish", "moderation", "hints"})
        self.assertEqual(verify.select(["Hitokoto/Domain/Journal.swift"]), {"ios", "history", "publish"})
        self.assertEqual(verify.select(["Backend/worker.mjs"]), {"web", "publish"})
        self.assertEqual(verify.select(["Backend/validation.mjs"]), {"publish", "moderation"})
        self.assertEqual(verify.select(["Backend/app-transaction.mjs"]), {"publish", "moderation"})

    def test_web_and_languages_are_independent(self):
        self.assertEqual(verify.select(["Backend/public/privacy.html"]), {"web"})
        self.assertEqual(verify.select(["Hitokoto/Resources/ar.lproj/Localizable.strings"]), {"languages"})
        self.assertEqual(verify.select(["E2E/tests/links.spec.ts", "Hitokoto/Views/HistoryView.swift"]),
                         {"web", "history", "showcase"})

    def test_photo_delivery_and_review_access(self):
        for path in ["Backend/public/topics/v1/year-1.json", "Backend/public/topics/v1/1/scene-01.webp",
                     "Backend/photos.wrangler.jsonc", "Hitokoto/Domain/Deck.swift"]:
            self.assertEqual(verify.select([path]), {"photos"})
        self.assertEqual(verify.select(["Backend/review-access.mjs"]), {"web"})

    def test_history_menu_and_public_deletion_follow_their_entry_points(self):
        def cases(view):
            groups = verify.select([f"Hitokoto/Views/{view}.swift"])
            return {test for group in groups for test in verify.NATIVE.get(group, [])}

        self.assertIn("testDraftIsSeparateFromSavedCaptions", cases("HistoryView"))
        self.assertIn("testMaximumTypeCanCorrectAnOverlongPublicName", cases("HistoryView"))
        self.assertNotIn("testMaximumTypeCanCorrectAnOverlongPublicName", cases("SettingsView"))
        for view in ["SettingsView", "WorldView"]:
            self.assertIn("testReaderStartsWithPublishedPostsAndErasureKeepsLocalAnswer", cases(view))

    def test_motion_coverage_uses_existing_flows(self):
        for file, case in [
            ("Compose", "testFlagChoiceBelongsToOnePostAndCanBeRemoved"),
            ("TodayView", "testPhotoZoomAndSettings"),
            ("Style", "testSharedEveningPhotoStaysPrivateAfterSaving"),
            ("HistoryView", "testMaximumTypeCanCorrectAndSaveCaption"),
            ("Participation", "testOptInShowcaseAndFirstReaction"),
            ("WorldView", "testSamePhotoOffersAnotherAnswerWithoutRevealingReactionCounts"),
            ("WorldView", "testOptInShowcaseAndFirstReaction"),
        ]:
            groups = verify.select([f"Hitokoto/Views/{file}.swift"])
            self.assertIn(case, {test for group in groups for test in verify.NATIVE.get(group, [])})

    def test_staged_untracked_and_renamed_files(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(verify, "ROOT", Path(folder)):
            verify.run("git", "init", "-q")
            (verify.ROOT / "old").touch()
            verify.run("git", "add", "old")
            verify.run("git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                       "commit", "--no-gpg-sign", "-qm", "initial")
            verify.run("git", "mv", "old", "new")
            (verify.ROOT / "new").write_text("changed")
            (verify.ROOT / "untracked").touch()
            self.assertEqual(verify.changed_paths("HEAD"), {"old", "new", "untracked"})

    def test_timings_ignore_skipped_targets_and_unit_tests(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "xcode.log"
            log.write_text("Test Case '-[HitokotoTests.TopicTests testDate]' passed (0.300 seconds).\n"
                           "Test Case '-[HitokotoUITests.PlayTests testSave]' failed (2.400 seconds).")
            self.assertEqual(verify.timings(log), [("testSave", 2.4)])
            report = log.with_suffix(".json")
            report.write_text(json.dumps({"run": {"results": [
                {"titlePath": ["save"], "attempts": [{"durationMs": 1250}]},
                {"titlePath": ["skip"], "attempts": []}
            ]}}))
            self.assertEqual(verify.timings(report), [("save", 1.25)])


if __name__ == "__main__":
    unittest.main()
