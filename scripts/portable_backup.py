"""Export a local EcoCast snapshot to an AES-256 ZIP readable on another device.

Install pyzipper==0.3.6. Use export SNAPSHOT, verify ARCHIVE or copy-password.
"""
import argparse
import getpass
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile


def windows_password(create=False):
    from windows_recovery import protect

    directory = Path(os.environ["LOCALAPPDATA"]) / "EcoCast" / "RecoveryKeys"
    directory.mkdir(parents=True, exist_ok=True)
    key = directory / "portable-password.dpapi"
    if create and not key.exists():
        password = secrets.token_urlsafe(32).encode("ascii")
        with tempfile.NamedTemporaryFile(dir=directory, delete=False) as tmp:
            tmp.write(protect(password))
        try:
            Path(tmp.name).rename(key)  # On Windows, never overwrites an existing key.
        except FileExistsError:
            Path(tmp.name).unlink()
    return protect(key.read_bytes(), decrypt=True)


def media_name(item):
    if not re.fullmatch(r"object-\d{6,}\.dpapi", item["file"]):
        raise ValueError("Invalid snapshot object identifier")
    return "media/" + item["file"].removesuffix(".dpapi")


def check_archive(path, password):
    import pyzipper

    with pyzipper.AESZipFile(path) as archive:
        archive.setpassword(password)
        manifest = json.loads(archive.read("manifest.json"))
        members = {"database.dump": manifest["database_sha256"]}
        members.update({media_name(item): item["sha256"] for item in manifest["objects"]})
        if len(archive.namelist()) != len(members) + 1 or set(archive.namelist()) != set(members) | {"manifest.json"}:
            raise ValueError("Incomplete recovery package")
        for name, digest in members.items():
            if hashlib.sha256(archive.read(name)).hexdigest() != digest:
                raise ValueError("Recovery checksum mismatch")
    return len(manifest["objects"])


def export(directory):
    import pyzipper
    from windows_recovery import protect

    if not re.fullmatch(r"\d{8}T\d{6}Z", directory.name):
        raise ValueError("Choose a completed timestamped snapshot")
    password = windows_password(create=True)
    manifest = protect((directory / "manifest.dpapi").read_bytes(), decrypt=True)
    data = json.loads(manifest)
    output_dir = directory.parent.parent / "Portable"
    output_dir.mkdir(exist_ok=True)
    output = output_dir / ("EcoCast-" + directory.name + ".zip")
    with tempfile.NamedTemporaryFile(dir=output_dir, delete=False) as tmp:
        partial = Path(tmp.name)
    try:
        with pyzipper.AESZipFile(partial, "w", compression=pyzipper.ZIP_STORED,
                                encryption=pyzipper.WZ_AES) as archive:
            archive.setpassword(password)
            archive.setencryption(pyzipper.WZ_AES, nbits=256)
            archive.writestr("manifest.json", manifest)
            archive.writestr("database.dump", protect((directory / "database.dpapi").read_bytes(), True))
            for item in data["objects"]:
                name = media_name(item)
                archive.writestr(name, protect((directory / item["file"]).read_bytes(), True))
        count = check_archive(partial, password)
        partial.replace(output)
        print(f"Verified database and {count} media files in {output}")
    finally:
        partial.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("export").add_argument("snapshot", type=Path)
    commands.add_parser("verify").add_argument("archive", type=Path)
    commands.add_parser("copy-password")
    args = parser.parse_args()
    if args.action == "export":
        export(args.snapshot)
    elif args.action == "verify":
        count = check_archive(args.archive, getpass.getpass("Recovery password: ").encode())
        print(f"Verified database and {count} media files")
    else:
        subprocess.run(["clip.exe"], input=windows_password().decode("ascii").encode("utf-16le"), check=True)
        print("Recovery password copied. Save it in your password manager, then clear the clipboard.")


if __name__ == "__main__":
    main()
