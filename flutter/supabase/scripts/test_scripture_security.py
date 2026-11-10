#!/usr/bin/env python3
"""Run private Scripture SQL regressions in an isolated local Docker database."""

import argparse
from pathlib import Path
import subprocess
import uuid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--container", default="ecocast-audit-postgres")
    args = parser.parse_args()
    flutter = Path(__file__).resolve().parents[2]
    migration = flutter / "supabase/migrations/20261109170851_authorize_private_scripture_broadcasts_20261109.sql"
    test = flutter / "test/scripture_broadcast_rls_test.sql"
    database = "ecocast_scripture_" + uuid.uuid4().hex[:10]

    def run(*command, **kwargs):
        result = subprocess.run(command, text=True, capture_output=True, **kwargs)
        if result.returncode:
            raise RuntimeError(result.stdout + result.stderr)
        return result.stdout + result.stderr

    run("docker", "exec", args.container, "createdb", "-U", "postgres", database)
    try:
        sql = test.read_text().replace("\\i :migration_file", migration.read_text())
        output = run("docker", "exec", "-i", args.container, "psql", "-U", "postgres",
                     "-d", database, "-X", "-v", "ON_ERROR_STOP=1", input=sql)
        for line in output.splitlines():
            if line.startswith("Private scripture broadcast policies:"):
                print(line)
    finally:
        run("docker", "exec", args.container, "dropdb", "-U", "postgres", "--if-exists", database)


if __name__ == "__main__":
    main()
