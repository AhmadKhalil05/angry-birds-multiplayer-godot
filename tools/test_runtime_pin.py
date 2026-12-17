"""Regression checks for the editor, CI and export version contract."""
from pathlib import Path
import struct
import tempfile
import unittest

from build_desktop import check_pack
from godot_runtime import ENGINE_VERSION, VERSION, matches_version
from setup_desktop_ci import RELEASE


class RuntimePin(unittest.TestCase):
    def test_release(self):
        self.assertEqual(VERSION, "4.7.2")
        self.assertTrue(matches_version("4.7.2.stable.official.ed1daf0bf"))
        self.assertTrue(matches_version("4.7.2"))
        for value in ("4.3.stable", "4.6.2.stable", "4.7.1", "4.7.2.rc1", "4.7.20", "4.8"):
            with self.subTest(value=value):
                self.assertFalse(matches_version(value))

    def test_ci_and_project(self):
        self.assertTrue(RELEASE.endswith(f"/{VERSION}-stable"))
        root = Path(__file__).resolve().parents[1]
        action = (root / ".github/actions/setup-godot/action.yml").read_text()
        self.assertIn(f"Godot_v{VERSION}-stable_linux.x86_64.zip", action)
        feature = ".".join(VERSION.split(".")[:2])
        self.assertIn(f'config/features=PackedStringArray("{feature}",', (root / "project.godot").read_text())

    def test_export_patch(self):
        with tempfile.TemporaryDirectory() as folder:
            pack = Path(folder) / "check.pck"
            pack.write_bytes(struct.pack("<4sIIII", b"GDPC", 4, *ENGINE_VERSION))
            check_pack(pack)
            pack.write_bytes(struct.pack("<4sIIII", b"GDPC", 4, 4, 7, 1))
            with self.assertRaises(RuntimeError):
                check_pack(pack)


if __name__ == "__main__":
    unittest.main()
