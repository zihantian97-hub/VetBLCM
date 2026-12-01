"""Build a source archive from Git-tracked files or the extracted manifest."""

import hashlib
import json
from pathlib import Path, PurePosixPath
import subprocess
import zipfile


def source_paths(root, manifest_path):
    if (root / ".git").exists():
        tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=root)
        paths = tracked.decode("utf-8").split("\0")[:-1]
    else:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        paths = [item["path"] for item in manifest["files"]]

    for name in sorted(set(paths) - {manifest_path.name}):
        relative = PurePosixPath(name)
        path = root / relative
        if relative.is_absolute() or root not in path.resolve().parents or not path.is_file():
            raise ValueError(f"Invalid or missing source file: {name}")
        yield name, path


def main():
    root = Path(__file__).resolve().parents[1]
    version = next(
        line.split(":", 1)[1].strip()
        for line in (root / "DESCRIPTION").read_text(encoding="utf-8").splitlines()
        if line.startswith("Version:")
    )
    archive_root = f"VetBLCM-{version}"
    output = root.parent / f"{archive_root}-source.zip"
    manifest_path = root / "release_manifest.json"
    files = []
    for name, path in source_paths(root, manifest_path):
        content = path.read_bytes()
        files.append({"path": name, "bytes": len(content), "sha256": hashlib.sha256(content).hexdigest()})

    manifest = {
        "application": "VetBLCM",
        "version": version,
        "kind": "source and simulated examples",
        "contains_empirical_study_data": False,
        "files": files,
    }
    manifest_path.write_bytes((json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for item in files:
            name = item["path"]
            archive.write(root / name, f"{archive_root}/{name}")
        archive.write(manifest_path, f"{archive_root}/{manifest_path.name}")

    with zipfile.ZipFile(output) as archive:
        if archive.testzip() is not None:
            raise ValueError("ZIP integrity check failed")
        for item in files:
            content = archive.read(f"{archive_root}/{item['path']}")
            if len(content) != item["bytes"] or hashlib.sha256(content).hexdigest() != item["sha256"]:
                raise ValueError(f"ZIP manifest mismatch: {item['path']}")

    digest = hashlib.sha256(output.read_bytes()).hexdigest()
    output.with_suffix(".zip.sha256").write_bytes(f"{digest}  {output.name}\n".encode("ascii"))
    print(json.dumps({"zip": str(output), "bytes": output.stat().st_size, "sha256": digest, "files": len(files) + 1}))


if __name__ == "__main__":
    main()
