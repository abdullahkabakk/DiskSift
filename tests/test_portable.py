import importlib.util
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

MODULE_PATH = Path(__file__).parents[1] / "portable" / "disksift.py"
SPEC = importlib.util.spec_from_file_location("disksift", MODULE_PATH)
disksift = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(disksift)


class ScanTests(unittest.TestCase):
    def test_visual_helpers_respect_color_and_scale_bars(self):
        self.assertEqual(disksift.paint("safe", "cyan", False), "safe")
        self.assertIn("\033[36m", disksift.paint("candidate", "cyan", True))
        self.assertEqual(len(disksift.size_bar(1, 1)), 12)
        self.assertEqual(disksift.size_bar(0, 100), "░" * 12)

    def test_scan_reports_recursive_sizes_and_labels(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cache = root / "build"
            cache.mkdir()
            (cache / "artifact.bin").write_bytes(b"x" * 4096)
            (root / "notes.txt").write_text("notes")

            rows = {row["name"]: row for row in disksift.scan(root)}

            self.assertGreaterEqual(rows["build"]["allocated_bytes"], 4096)
            self.assertEqual(rows["build"]["classification"], "CANDIDATE")
            self.assertEqual(rows["notes.txt"]["classification"], "CAUTION")
            self.assertFalse(rows["build"]["incomplete"])

    def test_scan_adds_transparent_category_groupings(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "video.mp4").write_bytes(b"m" * 128)
            (root / "node_modules").mkdir()
            (root / "node_modules" / "pkg.js").write_text("module")
            rows = disksift.scan(root)
            totals = dict(disksift.category_totals(rows))
            self.assertIn("Media", totals)
            self.assertIn("Development", totals)
            self.assertEqual(sum(totals.values()), sum(row["allocated_bytes"] for row in rows))

    def test_exclusions_match_basenames_recursively(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "keep.txt").write_text("keep")
            (root / "node_modules" / "package").mkdir(parents=True)
            (root / "node_modules" / "package" / "large.js").write_text("large")
            rows = disksift.scan(root, {"node_modules"})
            self.assertEqual([row["name"] for row in rows], ["keep.txt"])

    @unittest.skipUnless(hasattr(os, "symlink"), "symlinks are unavailable")
    def test_measure_does_not_follow_symlink(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            outside = root / "outside"
            outside.mkdir()
            (outside / "large.dat").write_bytes(b"z" * 10000)
            link = root / "link"
            try:
                link.symlink_to(outside, target_is_directory=True)
            except OSError as error:
                self.skipTest(f"symlink creation not permitted: {error}")

            size, count, incomplete = disksift.measure(link)

            self.assertEqual(count, 1)
            self.assertFalse(incomplete)
            self.assertLess(size, 10000)

    def test_json_cli_has_completeness_and_size_fields(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "one.txt").write_text("one")
            with mock.patch("sys.argv", ["disksift", "scan", tmp, "--json"]):
                from contextlib import redirect_stdout
                from io import StringIO
                out = StringIO()
                with redirect_stdout(out):
                    self.assertEqual(disksift.main(), 0)
            import json
            report = json.loads(out.getvalue())
            self.assertEqual(report["direct_item_count"], 1)
            self.assertEqual(report["returned_item_count"], 1)
            self.assertIn("allocated_bytes", report["items"][0])
            self.assertIn("incomplete", report["items"][0])

    def test_version_is_available(self):
        from contextlib import redirect_stdout
        from io import StringIO
        with mock.patch("sys.argv", ["disksift", "--version"]):
            out = StringIO()
            with redirect_stdout(out):
                with self.assertRaises(SystemExit) as result:
                    disksift.main()
        self.assertEqual(result.exception.code, 0)
        self.assertIn("disksift", out.getvalue())

    def test_browser_handles_scan_cancellation_without_traceback(self):
        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(disksift, "scan", side_effect=KeyboardInterrupt()):
                self.assertEqual(disksift.browse(Path(tmp)), 130)


class SafetyTests(unittest.TestCase):
    def test_preflight_rejects_sensitive_components(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "ordinary"
            (root / ".ssh").mkdir(parents=True)
            (root / ".ssh" / "id_ed25519").write_text("secret")
            ok, reason = disksift.validate_tree(root, root.stat().st_dev)
            self.assertFalse(ok)
            self.assertIn("Sensitive", reason)

    @unittest.skipUnless(hasattr(os, "link"), "hard links are unavailable")
    def test_preflight_rejects_hard_links(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            first = root / "first"
            first.write_text("shared")
            os.link(first, root / "second")
            ok, reason = disksift.validate_tree(first, first.stat().st_dev)
            self.assertFalse(ok)
            self.assertIn("Hard-linked", reason)

    def test_trash_requires_confirmation_and_refuses_home(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "item.txt"
            target.write_text("payload")
            with self.assertRaisesRegex(ValueError, "Confirmation"):
                disksift.trash(target, "no")
        with self.assertRaisesRegex(ValueError, "filesystem root or the whole home"):
            disksift.trash(Path.home(), "TRASH")

    @unittest.skipUnless(disksift.platform.system() == "Linux", "Linux Trash backend only")
    def test_linux_trash_moves_without_overwriting(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data_home = root / "data"
            data_home.mkdir()
            source = root / "item.txt"
            source.write_text("payload")
            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}):
                result = disksift.linux_trash(source, source.stat().st_dev)
            self.assertFalse(source.exists())
            self.assertEqual(result.read_text(), "payload")
            self.assertTrue((data_home / "Trash" / "info" / f"{result.name}.trashinfo").exists())

    @unittest.skipUnless(disksift.platform.system() == "Linux", "Linux Trash backend only")
    def test_linux_restore_round_trip_and_conflict_safety(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data_home = root / "data"
            data_home.mkdir()
            original = root / "restore-me.txt"
            original.write_text("original")
            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}):
                trashed = disksift.linux_trash(original, original.stat().st_dev)
                restored = disksift.linux_restore(trashed)
            self.assertEqual(restored, original)
            self.assertEqual(original.read_text(), "original")
            self.assertFalse(trashed.exists())

            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}):
                trashed = disksift.linux_trash(original, original.stat().st_dev)
                original.write_text("keep this")
                with self.assertRaises(FileExistsError):
                    disksift.linux_restore(trashed)
            self.assertEqual(original.read_text(), "keep this")
            self.assertTrue(trashed.exists())

    @unittest.skipUnless(disksift.platform.system() == "Linux", "Linux Trash backend only")
    def test_confirmed_linux_trash_uses_safe_preflight(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data_home = root / "data"
            data_home.mkdir()
            target = root / "ordinary.txt"
            target.write_text("payload")
            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}):
                disksift.trash(target, "TRASH")
            self.assertFalse(target.exists())
            trashed = data_home / "Trash" / "files" / "ordinary.txt"
            self.assertEqual(trashed.read_text(), "payload")

    @unittest.skipUnless(disksift.platform.system() == "Linux", "Linux Trash backend only")
    def test_browser_batch_preview_requires_one_confirmation(self):
        from contextlib import redirect_stdout
        from io import StringIO
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data_home = root / "data"
            data_home.mkdir()
            folder = root / "folder"
            folder.mkdir()
            first = folder / "first.txt"
            second = folder / "second.txt"
            first.write_text("first")
            second.write_text("second")
            commands = iter(["s 1", "s 2", "t", "TRASH", "q"])
            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}), mock.patch("builtins.input", side_effect=lambda *_: next(commands)):
                output = StringIO()
                with redirect_stdout(output):
                    self.assertEqual(disksift.browse(folder), 0)
            self.assertFalse(first.exists())
            self.assertFalse(second.exists())
            self.assertIn("Moved 2 of 2 selected items", output.getvalue())

    @unittest.skipUnless(disksift.platform.system() == "Linux", "Linux session undo only")
    def test_browser_u_restores_latest_linux_move(self):
        from contextlib import redirect_stdout
        from io import StringIO
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            data_home = root / "data"
            data_home.mkdir()
            folder = root / "folder"
            folder.mkdir()
            target = folder / "restore-me.txt"
            target.write_text("keep")
            commands = iter(["t 1", "TRASH", "u", "q"])
            with mock.patch.dict(os.environ, {"XDG_DATA_HOME": str(data_home)}), mock.patch("builtins.input", side_effect=lambda *_: next(commands)):
                output = StringIO()
                with redirect_stdout(output):
                    self.assertEqual(disksift.browse(folder), 0)
            self.assertEqual(target.read_text(), "keep")
            self.assertIn("Restored:", output.getvalue())


if __name__ == "__main__":
    unittest.main()
