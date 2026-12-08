#!/usr/bin/env python3
"""Keep ./inkscape on the flake-locked upstream commit, with patches/*.patch applied on a `patched` branch."""

import argparse
import json
import subprocess
import sys
import tempfile
from collections.abc import Callable
from pathlib import Path
from typing import TypedDict, cast, final

BRANCH = 'patched'
INPUT = 'inkscape-src'


class Locked(TypedDict):
    rev: str


class Node(TypedDict):
    locked: Locked


class Lock(TypedDict):
    nodes: dict[str, Node]


class Abort(Exception):
    pass


def read_lock(path: Path) -> Lock:
    return cast(Lock, json.loads(path.read_text()))


def run(*args: str, cwd: Path) -> None:
    _ = subprocess.run(args, cwd=cwd, check=True)


def output(*args: str, cwd: Path, stdin: str | None = None) -> str:
    return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True, input=stdin).stdout


def succeeds(*args: str, cwd: Path) -> bool:
    return subprocess.run(args, cwd=cwd, check=False, capture_output=True).returncode == 0


def find_root(start: Path) -> Path:
    for candidate in (start, *start.parents):
        lock = candidate / 'flake.lock'
        if lock.is_file() and INPUT in read_lock(lock)['nodes']:
            return candidate
    raise Abort(f'no flake.lock with an {INPUT!r} input above {start}')


@final
class Wrapper:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.src = root / 'inkscape'
        self.patch_dir = root / 'patches'

    def locked_rev(self) -> str:
        return read_lock(self.root / 'flake.lock')['nodes'][INPUT]['locked']['rev']

    def patches(self) -> list[Path]:
        return sorted(self.patch_dir.glob('*.patch'))

    def git(self, *args: str) -> None:
        run('git', *args, cwd=self.src)

    def git_output(self, *args: str, stdin: str | None = None) -> str:
        return output('git', *args, cwd=self.src, stdin=stdin)

    def has_branch(self) -> bool:
        return succeeds('git', 'rev-parse', '--verify', '--quiet', f'refs/heads/{BRANCH}', cwd=self.src)

    def patch_ids(self, diffs: str) -> set[str]:
        return {line.split()[0] for line in self.git_output('patch-id', '--stable', stdin=diffs).splitlines()}

    def require_no_am(self) -> None:
        if (self.src / self.git_output('rev-parse', '--git-path', 'rebase-apply').strip()).is_dir():
            raise Abort('inkscape/: git am in progress, finish or abort it first')

    def guard(self) -> None:
        """Refuse to reset inkscape/ while it holds work that patches/ doesn't."""
        self.require_no_am()
        if self.git_output('status', '--porcelain', '--ignore-submodules=all'):
            raise Abort('inkscape/: uncommitted changes')
        if not self.has_branch():
            return
        branch_diffs = self.git_output('log', '-p', '--format=commit %H', BRANCH, '--not', '--remotes=origin')
        exported_diffs = ''.join(patch.read_text() for patch in self.patches())
        if self.patch_ids(branch_diffs) - self.patch_ids(exported_diffs):
            raise Abort(f"inkscape/: '{BRANCH}' has commits missing from patches/, run 'just app export-patches' first")

    def apply(self) -> None:
        self.guard()
        rev = self.locked_rev()
        self.git('fetch', 'origin', 'master')
        if not succeeds('git', 'cat-file', '-e', f'{rev}^{{commit}}', cwd=self.src):
            self.git('fetch', 'origin', rev)
        self.git('checkout', '-B', BRANCH, rev)
        self.git('submodule', 'update', '--init', '--recursive')
        run('git', 'update-index', '--cacheinfo', f'160000,{rev},inkscape', cwd=self.root)
        if patches := self.patches():
            self.git('am', '--3way', *map(str, patches))

    def export(self) -> None:
        self.require_no_am()
        if not self.has_branch():
            raise Abort(f"inkscape/: no '{BRANCH}' branch, run 'just app apply' first")
        self.patch_dir.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=self.patch_dir) as staging:
            self.git(
                'format-patch',
                '--zero-commit',
                '--no-signature',
                # A series-wide "[PATCH n/m]" would rewrite every patch on each addition.
                '--no-numbered',
                '-o',
                staging,
                f'{self.locked_rev()}..{BRANCH}',
            )
            for patch in self.patches():
                patch.unlink()
            for patch in Path(staging).glob('*.patch'):
                _ = patch.rename(self.patch_dir / patch.name)

    def tracked(self) -> None:
        """Nix copies only git-tracked files into the store, so an untracked patch would silently not apply."""
        untracked = output('git', 'ls-files', '--others', '--exclude-standard', 'patches', cwd=self.root)
        if untracked:
            raise Abort(f'git add these patches first:\n{untracked}')

    def commands(self) -> dict[str, Callable[[], None]]:
        return {'apply': self.apply, 'export': self.export, 'guard': self.guard, 'tracked': self.tracked}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    _ = parser.add_argument(
        'command',
        choices=['apply', 'export', 'guard', 'tracked'],
        help=(
            'apply: reset to the locked rev and apply the series; '
            'export: rewrite patches/ from the branch; '
            'guard: fail if a reset would lose work; '
            'tracked: fail on untracked patches'
        ),
    )
    command = cast(str, parser.parse_args().command)
    try:
        Wrapper(find_root(Path.cwd())).commands()[command]()
    except Abort as error:
        print(error, file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        return error.returncode
    return 0


if __name__ == '__main__':
    sys.exit(main())
