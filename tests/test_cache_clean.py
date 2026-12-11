#!/usr/bin/env python3
"""Isolated Linux regression tests; requires zsh and a non-root user."""
import os
import pathlib
import pty
import select
import shutil
import subprocess
import tempfile
import time
import unittest

SOURCE = pathlib.Path(__file__).resolve().parents[1] / "functions/cache-clean.zsh"


@unittest.skipUnless(shutil.which("zsh") and os.geteuid() != 0, "requires non-root Linux with zsh")
class CacheCleanTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = pathlib.Path(self.tmp.name)
        self.root = self.home / ".cache"
        for name in ("pip", "node-gyp", "opencode", "google-chrome/Default/Cache",
                     "google-chrome/Default/Local Storage"):
            path = self.root / name
            path.mkdir(parents=True)
            (path / "marker").write_text("fixture")
        self.env = dict(os.environ, HOME=str(self.home), CACHE_CLEAN_SOURCE=str(SOURCE))

    def command(self, *args):
        return ["zsh", "-f", "-c", 'source "$CACHE_CLEAN_SOURCE"; cache-clean "$@"', "test", *args]

    def run_plain(self, *args):
        return subprocess.run(self.command(*args), env=self.env, text=True,
                              capture_output=True, input="y\n", timeout=15)

    def interact(self, answer, *args, before_answer=None):
        master, slave = pty.openpty()
        proc = subprocess.Popen(self.command(*args), env=self.env, stdin=slave,
                                stdout=slave, stderr=slave)
        os.close(slave)
        output = b""
        try:
            deadline = time.monotonic() + 15
            while b"[y/N]:" not in output:
                self.assertLess(time.monotonic(), deadline, output)
                if select.select([master], [], [], 0.2)[0]:
                    output += os.read(master, 65536)
            self.assertIn(b"Python pip package cache", output)
            self.assertIn(b"/.cache/pip", output)
            self.assertIn(b"Total candidate usage", output)
            if before_answer:
                before_answer()
            os.write(master, answer)
            proc.wait(timeout=15)
            return proc.returncode
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
            os.close(master)

    def test_dry_run(self):
        result = self.run_plain("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Python pip package cache", result.stdout)
        self.assertNotIn("Node.js build headers", result.stdout)
        self.assertTrue((self.root / "pip/marker").exists())

    def test_noninteractive_refusal(self):
        self.assertNotEqual(self.run_plain().returncode, 0)
        self.assertTrue((self.root / "pip/marker").exists())

    def test_cancel(self):
        self.assertEqual(self.interact(b"\n"), 0)
        self.assertTrue((self.root / "pip/marker").exists())

    def test_confirm_and_protect(self):
        self.assertEqual(self.interact(b"y\n"), 0)
        self.assertFalse((self.root / "pip").exists())
        self.assertFalse((self.root / "google-chrome/Default/Cache").exists())
        for name in ("node-gyp", "opencode", "google-chrome/Default/Local Storage"):
            self.assertTrue((self.root / name / "marker").exists())

    def test_downloads_opt_in(self):
        self.assertEqual(self.interact(b"y\n", "--downloads"), 0)
        self.assertFalse((self.root / "node-gyp").exists())

    def test_symlink_refused(self):
        outside = self.home / "outside"
        outside.mkdir()
        (outside / "marker").write_text("keep")
        shutil.rmtree(self.root / "pip")
        (self.root / "pip").symlink_to(outside, target_is_directory=True)
        result = self.run_plain("--dry-run")
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue((outside / "marker").exists())
        self.assertIn("[SKIP]", result.stderr)

    def test_replaced_target_skipped(self):
        def replace():
            (self.root / "pip").rename(self.root / "pip-old")
            (self.root / "pip").mkdir()
            (self.root / "pip/marker").write_text("replacement")
        self.assertNotEqual(self.interact(b"y\n", before_answer=replace), 0)
        self.assertTrue((self.root / "pip/marker").exists())
        self.assertTrue((self.root / "pip-old/marker").exists())


if __name__ == "__main__":
    unittest.main()
