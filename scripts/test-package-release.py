#!/usr/bin/env python3
import importlib.util
import pathlib
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("packager", pathlib.Path(__file__).with_name("package-release.py"))
packager = importlib.util.module_from_spec(spec)
spec.loader.exec_module(packager)


class PackageTests(unittest.TestCase):
    def fixture(self, path):
        root = pathlib.Path(path)
        (root / "Source").mkdir()
        for name in sorted(packager.REQUIRED):
            target = root / "Source" / name if name.endswith(".swift") else root / name
            target.write_bytes(name.encode())
        return root

    def test_exact_files_and_deterministic_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.fixture(tmp)
            data = packager.collect(root)
            self.assertEqual(set(data), packager.REQUIRED)
            self.assertEqual(packager.encoded_json(data), packager.encoded_json(dict(reversed(list(data.items())))))

    def test_unsafe_filenames_and_links(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.fixture(tmp)
            unsafe = root / "Source" / "bad-name.swift"
            unsafe.write_bytes(b"fixture")
            with self.assertRaises(ValueError):
                packager.collect(root)
            unsafe.unlink()
            (root / "Source" / "Extra.swift").symlink_to(root / "Install.command")
            with self.assertRaises(ValueError):
                packager.collect(root)

    def test_missing_and_empty_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.fixture(tmp)
            (root / "Source" / "Updates.swift").unlink()
            with self.assertRaises(ValueError):
                packager.collect(root)
            (root / "Source" / "Updates.swift").touch()
            with self.assertRaises(ValueError):
                packager.collect(root)

    def test_caps(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = self.fixture(tmp)
            (root / "Source" / "Extra.swift").write_bytes(b"x" * 1_000_001)
            with self.assertRaises(ValueError):
                packager.collect(root)


if __name__ == "__main__":
    unittest.main()
