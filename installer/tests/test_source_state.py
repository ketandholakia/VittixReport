"""The build record must report the real state of the installer sources."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from source_state import installer_source_state


class InstallerSourceStateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name)
        (self.repo / 'installer').mkdir()
        (self.repo / 'installer/setup.iss').write_text('one\n')
        self.git('init', '-q')
        self.git('add', '.')
        self.git('-c', 'user.name=t', '-c', 'user.email=t@example.invalid',
                 '-c', 'commit.gpgsign=false', 'commit', '-q', '-m', 'base')

    def git(self, *args):
        subprocess.run(['git', *args], cwd=self.repo, check=True)

    def test_clean_sources_are_reported_as_committed(self):
        self.assertEqual(installer_source_state(self.repo), 'committed')

    def test_changes_outside_installer_are_ignored(self):
        (self.repo / 'other.txt').write_text('x\n')
        self.assertEqual(installer_source_state(self.repo), 'committed')

    def test_modified_source_is_reported(self):
        (self.repo / 'installer/setup.iss').write_text('two\n')
        self.assertIn('uncommitted', installer_source_state(self.repo))

    def test_untracked_source_is_reported(self):
        (self.repo / 'installer/new.inc').write_text('x\n')
        self.assertIn('uncommitted', installer_source_state(self.repo))


if __name__ == '__main__':
    unittest.main()
