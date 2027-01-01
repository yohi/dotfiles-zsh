#!/usr/bin/env python3
"""Isolated tests for the optional dotfiles-git lg integration."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

SOURCE = pathlib.Path(__file__).resolve().parents[1] / "zshrc"
ZSH = shutil.which("zsh")


@unittest.skipUnless(ZSH, "requires zsh")
class LazygitLoaderTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="zsh worktree ")
        self.addCleanup(tmp.cleanup)
        self.home = pathlib.Path(tmp.name)
        components = self.home / "components"
        config = components / "dotfiles-zsh"
        config.mkdir(parents=True)
        # Exercise the real startup prefix (root resolution and aliases)
        # without running the unrelated plugin and authentication setup.
        prefix, separator, _ = SOURCE.read_text().partition("# ディレクトリ作成と移動")
        self.assertTrue(separator, "startup prefix delimiter missing")
        (config / "zshrc").write_text(prefix)

        (self.home / ".zshrc").symlink_to(config / "zshrc")
        self.wrapper = components / "dotfiles-git/lazygit/_shell/lazygit-worktree.zsh"
        self.env = {
            "HOME": str(self.home),
            "ZDOTDIR": str(self.home),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "PATH": "/usr/bin:/bin",
            "TERM": "dumb",
        }

    def run_zsh(self, assertions):
        result = subprocess.run(
            [ZSH, "-f", "-c", 'source "$HOME/.zshrc"\n' + assertions],
            cwd=self.home, env=self.env, capture_output=True, text=True, timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_missing_component_preserves_alias(self):
        self.run_zsh('[[ ${aliases[lg]} == lazygit ]] && (( ! ${+functions[lg]} ))')

    def test_directory_is_not_sourced(self):
        self.wrapper.mkdir(parents=True)
        self.run_zsh('[[ ${aliases[lg]} == lazygit ]] && (( ! ${+functions[lg]} ))')

    def test_optional_function_replaces_alias_and_survives_reload(self):
        self.wrapper.parent.mkdir(parents=True)
        # Test the loader contract, not the implementation owned by dotfiles-git.
        self.wrapper.write_text('unalias lg 2>/dev/null || true\nlg() { cd -- "$1"; }\n')
        (self.home / "selected worktree").mkdir()
        self.run_zsh("""
            (( ${+functions[lg]} && ! ${+aliases[lg]} )) || exit 1
            source "$HOME/.zshrc"
            (( ${+functions[lg]} && ! ${+aliases[lg]} )) || exit 2
            eval 'lg "$HOME/selected worktree"' || exit 3
            [[ "$PWD" == "$HOME/selected worktree" ]]
        """)


if __name__ == "__main__":
    unittest.main()
