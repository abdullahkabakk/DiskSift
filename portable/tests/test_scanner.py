import os
from pathlib import Path
import tempfile
import unittest

from disksift_portable.scanner import is_link, protected_name, scan


class ScannerTests(unittest.TestCase):
    def test_ranking_and_limit(self):
        with tempfile.TemporaryDirectory() as root:
            for i in range(10):
                Path(root, f"file{i}").write_bytes(b"x" * ((i + 1) * 8192))
            result = scan(root, 3)
            self.assertEqual(result.count, 10)
            self.assertEqual(len(result.items), 3)
            self.assertGreaterEqual(result.items[0].usage.size, result.items[-1].usage.size)
            self.assertGreater(result.total.size, result.items[0].usage.size)

    def test_protected_and_no_follow(self):
        with tempfile.TemporaryDirectory() as root:
            Path(root, ".env").write_text("fixture")
            Path(root, "folder").mkdir()
            try:
                os.symlink(root, Path(root, "folder", "loop"), target_is_directory=True)
            except OSError:
                self.skipTest("symlinks unavailable")
            result = scan(root)
            self.assertTrue(all(item.protected for item in result.items))
            self.assertTrue(protected_name("id.pem"))
            self.assertTrue(is_link(os.lstat(Path(root, "folder", "loop"))))

    def test_invalid_limit(self):
        with self.assertRaises(ValueError):
            scan(".", 0)


if __name__ == "__main__":
    unittest.main()
