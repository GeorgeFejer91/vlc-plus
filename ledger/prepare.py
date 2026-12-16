"""Recreate the pinned Runner execution sources under the ignored build root."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "ledger"
BASE = "9fb964a9343639da68d4362ab4d846eaeb64188f"
ORIGIN = "https://github.com/GeorgeFejer91/experiment-runner.git"


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def prepare(repository):
    OUT.mkdir(parents=True, exist_ok=True)
    if repository is None:
        repository = OUT / "upstream.git"
        if not repository.exists():
            run("git", "init", "--bare", repository)
        run("git", "-C", repository, "fetch", "--no-tags", "--depth=1", ORIGIN, BASE)
    archive = OUT / "runner-source.zip"
    run("git", "-C", repository.resolve(), "archive", "--format=zip", "-o", archive, BASE,
        "native", "experiment-runner", "experiment-planner/web", "scripts", "docs", "test",
        "LICENSE", "package.json", "pnpm-lock.yaml", "pnpm-workspace.yaml", "rust-toolchain.toml")
    source = OUT / "source"
    # Apply both patches to pristine inputs on every build. Some patch entries
    # create files, so re-extracting directly over a previous build would fail.
    with tempfile.TemporaryDirectory(dir=OUT) as work:
        tree = Path(work)
        with zipfile.ZipFile(archive) as z:
            if z.comment.decode("ascii") != BASE:
                raise ValueError("Runner archive does not match the pinned commit")
            z.extractall(tree)
        for patch in ("runner.patch", "integration.patch"):
            run("git", "apply", "--directory=" + tree.relative_to(ROOT).as_posix(), ROOT / "ledger" / patch)
        for filename in ("decoder.rs", "vlc.rs", "video.mjs", "labels.mjs"):
            folder = "native/src" if filename.endswith(".rs") else "experiment-runner/src"
            shutil.copyfile(ROOT / "ledger" / filename, tree / folder / filename)
        shutil.copytree(tree, source, dirs_exist_ok=True)
    print("Prepared VLC+ experiment mode with Runner", BASE)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--repository", type=Path, help="Local Git object source for offline builds")
    prepare(parser.parse_args().repository)
