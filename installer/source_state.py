"""Whether the installer sources used for a build match the checked-out commit."""
import subprocess


def installer_source_state(repo):
    changes = subprocess.check_output(
        ['git', 'status', '--porcelain', '--untracked-files=all', '--', 'installer'],
        cwd=repo, text=True).strip()
    if changes:
        return 'uncommitted changes in installer/; see installer-source-manifest.json'
    return 'committed'
