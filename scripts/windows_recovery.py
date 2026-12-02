"""Create and verify a current-Windows-user encrypted EcoCast recovery snapshot.

Run on the owner's Windows PC with an authenticated Supabase CLI, PostgreSQL
client binaries and Python 3. No database or service credentials are saved.
"""
import argparse
import ctypes
from ctypes import wintypes
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import urllib.parse
import urllib.request

PROJECT = "rxhtbajuimtfnjbqhfji"
RECOVERY_SCHEMAS = ("auth", "public", "storage", "ecocast_private", "private", "supabase_migrations")


class Blob(ctypes.Structure):
    _fields_ = [("size", wintypes.DWORD), ("data", ctypes.c_void_p)]


def protect(data, decrypt=False):
    buf = ctypes.create_string_buffer(data)
    source = Blob(len(data), ctypes.addressof(buf))
    out = Blob()
    fn = (ctypes.windll.crypt32.CryptUnprotectData if decrypt
          else ctypes.windll.crypt32.CryptProtectData)
    if not fn(ctypes.byref(source), None, None, None, None, 1, ctypes.byref(out)):
        raise ctypes.WinError()
    try:
        return ctypes.string_at(out.data, out.size)
    finally:
        ctypes.windll.kernel32.LocalFree(ctypes.c_void_p(out.data))


def verified_write(path, raw):
    path.write_bytes(protect(raw))
    digest = hashlib.sha256(raw).digest()
    if hashlib.sha256(protect(path.read_bytes(), decrypt=True)).digest() != digest:
        raise RuntimeError("Encrypted snapshot failed read-back verification")
    return digest.hex()


def run(args, *, env=None, data=None):
    proc = subprocess.run(args, env=env, input=data, capture_output=True)
    if proc.returncode:
        # pg_dump diagnostics can include private row values and identifiers.
        raise RuntimeError(Path(args[0]).name + " failed (exit " + str(proc.returncode) + ")")
    return proc.stdout


class RejectRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise RuntimeError("Unexpected redirect during authenticated storage download")


def verify_archive(pg, archive):
    restore = str(pg / "pg_restore.exe")
    inventory = run([restore, "--list"], data=archive).decode()
    schemas = set(re.findall(r"^\d+; \d+ \d+ SCHEMA - (\S+) ", inventory, re.MULTILINE))
    missing = set(RECOVERY_SCHEMAS) - schemas
    if missing:
        raise RuntimeError("Recovery archive lacks required schemas: " + ", ".join(sorted(missing)))
    run([restore, "--file=NUL"], data=archive)


def storage_listing(pg, env):
    return json.loads(run([
        str(pg / "psql.exe"), "-XqAt", "-v", "ON_ERROR_STOP=1",
        "-c", "set role postgres", "-c",
        """select coalesce(json_agg(json_build_object(
            'id', id, 'bucket', bucket_id, 'name', name, 'size', metadata->>'size',
            'version', version, 'updated_at', updated_at) order by id), '[]'::json)
            from storage.objects""",
    ], env=env))


def database_environment(cli):
    shell = run([cli, "db", "dump", "--dry-run", "--project-ref", PROJECT]).decode()
    import shlex
    env = dict(os.environ, PGSSLMODE="require", PGCONNECT_TIMEOUT="20")
    for line in shell.splitlines():
        if line.startswith("export PG"):
            name, value = line[7:].split("=", 1)
            env[name] = shlex.split(value)[0]
    if not all(env.get(k) for k in ["PGHOST", "PGDATABASE", "PGUSER", "PGPASSWORD"]):
        raise RuntimeError("Temporary database connection unavailable")
    return env


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pg-bin", type=Path, required=True)
    parser.add_argument("--verify", type=Path, help="Recheck an existing snapshot offline")
    args = parser.parse_args()
    pg = args.pg_bin
    if args.verify:
        directory = args.verify
        manifest = json.loads(protect((directory / "manifest.dpapi").read_bytes(), True))
        db = protect((directory / "database.dpapi").read_bytes(), True)
        if hashlib.sha256(db).hexdigest() != manifest["database_sha256"]:
            raise RuntimeError("Database digest mismatch")
        verify_archive(pg, db)
        for item in manifest["objects"]:
            raw = protect((directory / item["file"]).read_bytes(), True)
            if hashlib.sha256(raw).hexdigest() != item["sha256"]:
                raise RuntimeError("Object digest mismatch")
        print("Offline verification passed for database and", len(manifest["objects"]), "objects")
        return
    cli = shutil.which("supabase.cmd")
    if not cli:
        raise RuntimeError("Supabase CLI not found")
    env = database_environment(cli)
    listing = storage_listing(pg, env)
    # The public and storage policies call helpers in the private schemas.
    # pg_dump does not automatically include dependencies outside selected schemas.
    dump = run([str(pg / "pg_dump.exe"), "-Fc", "--role=postgres", "--strict-names",
                *["--schema=" + schema for schema in RECOVERY_SCHEMAS]], env=env)
    verify_archive(pg, dump)
    root = Path(os.environ["LOCALAPPDATA"]) / "EcoCast" / "Recovery"
    root.mkdir(parents=True, exist_ok=True)
    directory = root / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ.incomplete")
    directory.mkdir()
    manifest = {"project": PROJECT, "database_sha256": verified_write(directory / "database.dpapi", dump), "objects":[]}
    keys = json.loads(run([cli, "projects", "api-keys", "--project-ref", PROJECT, "-o", "json"]))
    key = next(k["api_key"] for k in keys if k["name"] == "service_role")
    downloader = urllib.request.build_opener(RejectRedirect())
    for i, obj in enumerate(listing):
        path = urllib.parse.quote(obj["bucket"] + "/" + obj["name"], safe="/")
        req = urllib.request.Request("https://" + PROJECT + ".supabase.co/storage/v1/object/authenticated/" + path,
                                     headers={"Authorization":"Bearer " + key, "apikey":key})
        with downloader.open(req, timeout=60) as response:
            raw = response.read()
        if obj["size"] is not None and len(raw) != int(obj["size"]):
            raise RuntimeError("Object changed during backup")
        name = f"object-{i:06d}.dpapi"
        manifest["objects"].append({**obj,"file":name,"sha256":verified_write(directory / name,raw)})
    # Storage transfers can outlast the CLI's temporary database credential.
    if storage_listing(pg, database_environment(cli)) != listing:
        raise RuntimeError("Storage changed during backup. Retry to create a consistent snapshot.")
    verified_write(directory / "manifest.dpapi",json.dumps(manifest).encode())
    destination=directory.with_suffix("")
    directory.rename(destination)
    print("Verified encrypted snapshot:", destination, "-", len(listing), "objects")


if __name__ == "__main__":
    main()
