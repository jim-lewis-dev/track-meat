"""Validate the receiver's first installation in an isolated user directory."""
from pathlib import Path
import json
import os
import tempfile
from unittest import TestCase
from unittest.mock import patch

import install


class ReceiverTests(TestCase):
    def setUp(self):
        home = tempfile.TemporaryDirectory(prefix="Track Meat ")
        self.addCleanup(home.cleanup)
        self.home = Path(home.name)
        self.launcher = self.home / ".local/bin/track-meat"
        self.entry = self.home / ".local/share/applications/track-meat.desktop"
        self.enterContext(patch.dict(os.environ, {"HOME": str(self.home), "XDG_DATA_HOME": "", "SUDO_USER": ""}))
        self.missing = self.enterContext(patch.object(install, "missing_packages", return_value=[]))
        self.request = self.enterContext(patch.object(install, "install_dependencies"))
        self.workbook = self.home / "training.ods"
        self.workbook.write_bytes(b"private content")
        self.addCleanup(lambda: self.assertEqual(self.workbook.read_bytes(), b"private content"))

    # Python 3.10 lacks TestCase.enterContext.
    def enterContext(self, context):
        result = context.__enter__()
        self.addCleanup(context.__exit__, None, None, None)
        return result

    def test_profile_and_existing_install(self):
        profile = json.loads((install.ROOT / "sync-subset.json").read_bytes())
        self.assertEqual(profile, dict(version=1, install=["install.py", "--unattended"],
                                       verify=["install.py", "--verify"]))
        for mode in ("install", "verify", "install", "verify"):
            self.assertEqual(install.main(profile[mode][1:]), 0)
        self.assertTrue(os.access(self.launcher, os.X_OK))
        self.assertIn("Icon=" + str(install.ROOT / "app/track-meat.png"), self.entry.read_text().splitlines())
        self.request.assert_not_called()

    def test_missing_packages_wait_for_interactive_session(self):
        self.missing.return_value = ["python3-uno"]
        self.assertEqual(install.main(["--unattended"]), 23)
        self.assertEqual(install.main(["--verify"]), 23)
        self.assertIn("--launch", self.launcher.read_text())
        self.request.assert_not_called()
        self.missing.side_effect = [["python3-uno"], [], []]
        with patch.object(os, "execv", side_effect=SystemExit(0)) as start, self.assertRaises(SystemExit):
            install.main(["--launch", str(self.workbook)])
        self.request.assert_called_once_with(["python3-uno"])
        self.assertEqual(start.call_args.args[1][-1], str(self.workbook))
        self.assertEqual(install.main(["--verify"]), 0)
        self.assertNotIn("--launch", self.launcher.read_text())

    def test_custom_desktop_entry_is_preserved(self):
        self.entry.parent.mkdir(parents=True)
        self.entry.write_text("custom")
        with self.assertRaisesRegex(SystemExit, "Preserving"):
            install.main(["--unattended"])
        self.assertFalse(self.launcher.exists())
        self.assertEqual(self.entry.read_text(), "custom")

    def test_verify_only_never_reinstalls(self):
        with self.assertRaises(SystemExit):
            install.main(["--verify"])
        self.assertFalse(self.entry.exists())
        self.assertFalse(self.launcher.exists())
