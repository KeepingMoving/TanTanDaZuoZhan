"""Assemble a ModelScope Studio upload from the game's release exports."""

import argparse
import gzip
import shutil
import tarfile
import tempfile
from pathlib import Path


SOURCES = Path(__file__).resolve().parent
PART_SIZE = 95_000_000
WEB_FILES = {
    "index.html", "index.js", "index.wasm", "index.pck", "index.png",
    "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js",
    "index.audio.position.worklet.js",
    "boot-arena.webp",
}


def add_file(archive, source, name, mode):
    entry = tarfile.TarInfo(name)
    stat = source.stat()
    entry.size = stat.st_size
    entry.mtime = int(stat.st_mtime)
    entry.mode = mode
    with source.open("rb") as stream:
        archive.addfile(entry, stream)


def bundle(web, server, engine, output):
    required = {"index.html", "index.js", "index.wasm", "index.pck",
                "boot-arena.webp", "index.icon.png"}
    found = {path.name for path in web.iterdir()}
    # Godot keeps obsolete sidecars when exporting over a previous release.
    found.discard("boot-bean-bun.webp")
    if required - found or found - WEB_FILES:
        raise ValueError(f"Web export missing {sorted(required - found)}, unexpected {sorted(found - WEB_FILES)}")
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        for path in output.iterdir():
            known = path.name in {"Dockerfile", "app.tar.gz"} or path.match("app.tar.gz.[0-9][0-9][0-9]")
            if not known or not path.is_file() or path.is_symlink():
                raise ValueError(f"Output contains an unrelated file: {path}")
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        work = Path(temp)
        upload = work / "upload"
        upload.mkdir()
        archive_path = work / "app.tar.gz"
        with archive_path.open("wb") as raw, gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0, compresslevel=6) as compressed:
            with tarfile.open(fileobj=compressed, mode="w|") as archive:
                add_file(archive, engine, "server", 0o755)
                add_file(archive, server, "server.pck", 0o644)
                add_file(archive, SOURCES / "nginx.conf", "nginx.conf", 0o644)
                add_file(archive, SOURCES / "start.sh", "start.sh", 0o755)
                for name in sorted(found):
                    add_file(archive, web / name, "web/" + name, 0o644)
        if archive_path.stat().st_size <= PART_SIZE:
            archive_path.rename(upload / archive_path.name)
        else:
            with archive_path.open("rb") as stream:
                part = 0
                while chunk := stream.read(PART_SIZE):
                    (upload / f"app.tar.gz.{part:03}").write_bytes(chunk)
                    part += 1
        shutil.copyfile(SOURCES / "Dockerfile", upload / "Dockerfile")
        previous = work / "previous"
        if output.exists():
            output.rename(previous)
        try:
            upload.rename(output)
        except OSError:
            if previous.exists():
                previous.rename(output)
            raise
    for file in sorted(output.iterdir()):
        print(f"{file}  ({file.stat().st_size:,} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--web", type=Path, required=True, help="Directory containing index.html")
    parser.add_argument("--server", type=Path, required=True, help="Dedicated server PCK")
    parser.add_argument("--engine", type=Path, required=True, help="Godot Linux x86_64 release template")
    parser.add_argument("--output", type=Path, required=True, help="Dedicated Studio upload directory")
    args = parser.parse_args()
    bundle(args.web, args.server, args.engine, args.output)
