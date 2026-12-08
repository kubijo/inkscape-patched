import json
import subprocess
from pathlib import Path

import pytest

from inkscape_patches import BRANCH, INPUT, Abort, Wrapper


def git(cwd: Path, *args: str) -> None:
    _ = subprocess.run(('git', *args), cwd=cwd, check=True, capture_output=True)


def git_output(cwd: Path, *args: str) -> str:
    return subprocess.run(('git', *args), cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def commit(repo: Path, name: str, content: str) -> None:
    _ = (repo / name).write_text(content)
    git(repo, 'add', name)
    git(repo, 'commit', '--quiet', '-m', f'edit {name}')


@pytest.fixture
def wrapper(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Wrapper:
    for key, value in {
        'HOME': str(tmp_path),
        'GIT_AUTHOR_NAME': 'Test',
        'GIT_AUTHOR_EMAIL': 'test@example.invalid',
        'GIT_COMMITTER_NAME': 'Test',
        'GIT_COMMITTER_EMAIL': 'test@example.invalid',
        'GIT_CONFIG_GLOBAL': '/dev/null',
    }.items():
        monkeypatch.setenv(key, value)

    seed = tmp_path / 'seed'
    seed.mkdir()
    git(seed, 'init', '--quiet', '--initial-branch=master')
    commit(seed, 'README', 'upstream\n')
    upstream = tmp_path / 'upstream.git'
    git(tmp_path, 'clone', '--quiet', '--bare', str(seed), str(upstream))

    root = tmp_path / 'wrapper'
    root.mkdir()
    git(root, 'init', '--quiet')
    lock = {'nodes': {INPUT: {'locked': {'rev': git_output(seed, 'rev-parse', 'HEAD')}}}}
    _ = (root / 'flake.lock').write_text(json.dumps(lock))
    git(root, 'clone', '--quiet', str(upstream), 'inkscape')
    git(root, 'add', 'inkscape')
    return Wrapper(root)


def test_apply_without_patches_checks_out_the_locked_rev(wrapper: Wrapper) -> None:
    wrapper.apply()

    assert git_output(wrapper.src, 'rev-parse', BRANCH) == wrapper.locked_rev()
    gitlink = git_output(wrapper.root, 'ls-files', '--stage', 'inkscape').split()
    assert gitlink[:2] == ['160000', wrapper.locked_rev()], 'gitlink must point at the upstream rev'


def test_round_trip_keeps_a_patch_across_apply(wrapper: Wrapper) -> None:
    wrapper.apply()
    commit(wrapper.src, 'README', 'patched\n')

    with pytest.raises(Abort, match='missing from patches/'):
        wrapper.guard()

    wrapper.export()
    assert [patch.name for patch in wrapper.patches()] == ['0001-edit-README.patch']
    wrapper.guard()

    wrapper.apply()
    assert (wrapper.src / 'README').read_text() == 'patched\n'
    assert git_output(wrapper.src, 'rev-list', '--count', f'{wrapper.locked_rev()}..{BRANCH}') == '1'


def test_guard_refuses_uncommitted_changes(wrapper: Wrapper) -> None:
    wrapper.apply()
    _ = (wrapper.src / 'README').write_text('dirty\n')

    with pytest.raises(Abort, match='uncommitted changes'):
        wrapper.guard()


def test_export_without_the_branch_keeps_the_series(wrapper: Wrapper) -> None:
    wrapper.patch_dir.mkdir()
    existing = wrapper.patch_dir / '0001-existing.patch'
    _ = existing.write_text('kept\n')

    with pytest.raises(Abort, match='no .patched. branch'):
        wrapper.export()
    assert existing.read_text() == 'kept\n'


def test_tracked_refuses_untracked_patches(wrapper: Wrapper) -> None:
    wrapper.patch_dir.mkdir()
    _ = (wrapper.patch_dir / '0001-new.patch').write_text('new\n')

    with pytest.raises(Abort, match='0001-new.patch'):
        wrapper.tracked()

    git(wrapper.root, 'add', 'patches')
    wrapper.tracked()
