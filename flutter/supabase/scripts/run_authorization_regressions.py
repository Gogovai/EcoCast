#!/usr/bin/env python3
"""Run creator and deleted-account Storage regressions in disposable Postgres.

Requires Docker, curl, Python 3, and network access for the pinned pgTAP source
and PostgreSQL image. No Supabase credentials or hosted database are used.
The app functions/policies under test are loaded from repository migrations;
only Supabase's Auth/Storage primitives and unrelated media tables are modeled.
"""

import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import tempfile
import time
import uuid


SUPABASE = Path(__file__).resolve().parents[1]
MIGRATIONS = SUPABASE / "migrations"
IMAGE = "postgres:17-alpine@sha256:3540c0362c809df084ffac0ae69fe794515f9de92692f02178bcdce0ef0302ac"
PGTAP_URL = "https://raw.githubusercontent.com/theory/pgtap/v1.3.4/sql/pgtap.sql.in"
PGTAP_SHA256 = "383ecd73edfd1c7ed5f3b835134ee1fe74e201ee31599346c92ea029b65dcdce"


def migration(filename):
    return (MIGRATIONS / filename).read_text()


def between(filename, start, end):
    source = migration(filename)
    return source[source.index(start):source.index(end, source.index(start))]


def function(filename, name):
    source = migration(filename)
    source = source[source.lower().index("create or replace function public." + name.lower() + "("):]
    match = re.search(r"AS\s+(\$[^$]*\$)", source, re.IGNORECASE)
    end = source.index(match.group(1), match.end()) + len(match.group(1))
    return source[:source.index(";", end) + 1] + "\n"


def bootstrap():
    sql = """
DO $$ BEGIN CREATE ROLE anon; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE authenticated; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE service_role BYPASSRLS; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
CREATE SCHEMA auth;
GRANT USAGE ON SCHEMA auth, public TO anon, authenticated, service_role;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid
$$;
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$
 SELECT nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role'
$$;
CREATE TABLE auth.users(id uuid PRIMARY KEY,instance_id uuid,aud text,role text,email text,
 encrypted_password text,raw_user_meta_data jsonb DEFAULT '{}',created_at timestamptz,updated_at timestamptz);
CREATE TABLE public.roles("Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),"Name" text UNIQUE);
INSERT INTO public.roles("Name") VALUES ('Listener'),('Creator');
CREATE TABLE public.user_roles("UserId" uuid,"RoleId" uuid REFERENCES public.roles("Id"),UNIQUE("UserId","RoleId"));
"""
    for table, column in [("podcasts", "CreatorId"), ("live_audio_rooms", "HostCreatorId"),
                          ("live_room_members", "UserId"), ("live_room_messages", "UserId"),
                          ("live_room_presence", "UserId"), ("live_room_reactions", "UserId")]:
        sql += f'CREATE TABLE public.{table}("{column}" uuid);\n'
    sql += migration("20260804000000_connect_user_profiles.sql")
    sql += """
ALTER TABLE public.users DROP CONSTRAINT users_role_check;
ALTER TABLE public.users ADD CONSTRAINT users_role_check CHECK(role IN ('listener','creator','admin','moderator'));
ALTER TABLE public.users ADD COLUMN status text NOT NULL DEFAULT 'active';
"""
    sql += function("20260804060000_connect_creator_economy.sql", "is_admin")
    sql += migration("20261020093000_protect_user_roles.sql")
    sql += function("20261020094500_trigger_invoker_rights.sql", "prevent_user_privilege_escalation")
    sql += function("20260904010000_podcast_hosting.sql", "is_creator")
    sql += migration("20261020103000_guard_creator_activation.sql")
    sql += """
CREATE TYPE public.application_status AS ENUM ('draft','submitted','under_review','approved','rejected','requires_changes');
CREATE TYPE public.verification_status AS ENUM ('pending','submitted','approved','rejected','expired');
"""
    sql += between("20261007000000_dmca_moderation_compliance.sql",
                   "create table if not exists public.creator_applications",
                   "create index if not exists idx_creator_applications_status")
    sql += between("20260805050000_add_payments_and_push.sql",
                   "CREATE TABLE IF NOT EXISTS public.subscriptions", "-- ── 2. Push tokens")
    sql += """
ALTER TABLE public.subscriptions DROP CONSTRAINT subscriptions_status_check;
ALTER TABLE public.subscriptions ADD COLUMN stripe_customer_id text, ADD COLUMN stripe_subscription_id text;
CREATE UNIQUE INDEX subscriptions_user_uniq ON public.subscriptions(user_id);
"""
    sql += migration("20261106050655_synchronize_creator_premium_badge_with_valid_subscription_status.sql")
    sql += """
REVOKE EXECUTE ON FUNCTION public.sync_subscription(uuid,text,text,timestamptz,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.sync_subscription(uuid,text,text,timestamptz,text,text) TO service_role;
ALTER TABLE public.podcasts ADD COLUMN "Id" uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 ADD COLUMN "Title" text, ADD COLUMN "Category" text, ADD COLUMN "Language" text,
 ADD COLUMN "IsPublic" boolean DEFAULT true, ADD COLUMN "Status" text;
CREATE TABLE public.episodes("Id" uuid PRIMARY KEY,"PodcastId" uuid REFERENCES public.podcasts("Id") ON DELETE CASCADE,
 "CreatorId" uuid REFERENCES public.users(id) ON DELETE CASCADE,"Title" text,"IsPremium" boolean,
 "IsPublished" boolean,"Status" text,"AudioUrl" text);
GRANT SELECT ON public.episodes, public.podcasts TO anon,authenticated,service_role;
CREATE SCHEMA storage;
GRANT USAGE ON SCHEMA storage TO anon,authenticated,service_role;
CREATE TABLE storage.buckets(id text PRIMARY KEY,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),bucket_id text REFERENCES storage.buckets(id),
 name text,metadata jsonb,UNIQUE(bucket_id,name));
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON storage.objects TO anon,authenticated,service_role;
CREATE FUNCTION storage.foldername(name text) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
 SELECT (string_to_array(name,'/'))[:array_length(string_to_array(name,'/'),1)-1]
$$;
-- Match the managed Storage guard, while still testing the real RLS policies.
CREATE FUNCTION storage.protect_delete() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF COALESCE(current_setting('storage.allow_delete_query',true),'false') != 'true' THEN
  RAISE EXCEPTION 'Direct deletion from storage tables is not allowed. Use the Storage API instead.' USING ERRCODE='42501';
 END IF;
 RETURN NULL;
END $$;
CREATE TRIGGER protect_objects_delete BEFORE DELETE ON storage.objects FOR EACH STATEMENT EXECUTE FUNCTION storage.protect_delete();
INSERT INTO storage.buckets(id,name,public) SELECT value,value,true FROM unnest(ARRAY['audio','covers','banners','thumbnails','verification']) value;
"""
    sql += between("20260817000000_sprint13_admin.sql", "CREATE TABLE IF NOT EXISTS public.admin_permissions", "-- Bootstrap:")
    sql += function("20260817000000_sprint13_admin.sql", "has_admin_permission")
    sql += between("20260804010000_connect_podcasts.sql", 'DROP POLICY IF EXISTS "covers_select_public"', "-- ── 9. Grants")
    sql += migration("20260805040000_add_avatars_bucket.sql")
    sql += between("20260805020000_add_creator_verification.sql", "CREATE POLICY verification_storage_owner", "-- ── 5. Submit RPC")
    sql += between("20261104151359_full_app_audit_repairs.sql", 'DROP POLICY IF EXISTS "Authorized reviewers can read verification documents"', "-- A moderator who approves")
    sql += migration("20261105203332_tighten_storage_owner_update_policies.sql")
    sql += migration("20261106120000_premium_audio_security_reproducible.sql")
    sql += migration("20261109055604_add_private_live_recording_drafts_20261109.sql")
    sql += migration("20261109060438_allow_owner_private_recording_upload_20261109.sql")
    sql += migration("20260805000000_add_delete_account_rpc.sql")
    return sql


def run(args, **kwargs):
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **kwargs)
    if result.returncode:
        raise RuntimeError(f"Local command failed ({result.returncode}): {result.stdout}")
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prove-before", action="store_true", help="also prove the original migrations fail the new security regressions")
    parser.add_argument("--reapply", action="store_true", help="also verify the pending migrations can be safely applied twice")
    parser.add_argument("--container", help="reuse a local PostgreSQL container with a disposable isolated database")
    args = parser.parse_args()
    suffix = uuid.uuid4().hex[:10]
    container = args.container or "ecocast-authorization-tests-" + suffix
    database = "ecocast_authorization_" + suffix
    with tempfile.TemporaryDirectory(prefix="ecocast-authorization-tests-") as directory:
        source = Path(directory) / "pgtap.sql.in"
        run(["curl", "-fsSL", PGTAP_URL, "-o", str(source)])
        if hashlib.sha256(source.read_bytes()).hexdigest() != PGTAP_SHA256:
            raise RuntimeError("Pinned pgTAP source checksum mismatch")
        # These substitutions match pgTAP's Makefile (NUMVERSION strips patch).
        pgtap = source.read_text().replace("__OS__", "linux").replace("__VERSION__", "1.3")
        try:
            if not args.container:
                run(["docker", "run", "--rm", "-d", "--network", "none", "--name", container,
                     "-e", "POSTGRES_HOST_AUTH_METHOD=trust", IMAGE])
            for _ in range(100):
                ready = subprocess.run(["docker", "exec", container, "pg_isready", "-U", "postgres"], capture_output=True)
                if ready.returncode == 0:
                    break
                time.sleep(0.1)
            else:
                raise RuntimeError("Disposable PostgreSQL did not become ready")

            def sql(content):
                return run(["docker", "exec", "-i", container, "psql", "-U", "postgres", "-d", database,
                            "-v", "ON_ERROR_STOP=1", "-X", "-q", "-A", "-t"], input=content)

            run(["docker", "exec", container, "psql", "-U", "postgres", "-v", "ON_ERROR_STOP=1",
                 "-c", f"CREATE DATABASE {database}"])
            sql(bootstrap())
            sql(pgtap)
            tests = ["creator_authorization_test.sql", "storage_account_liveness_test.sql"]
            if args.prove_before:
                for test in tests:
                    output = sql((SUPABASE / "tests" / test).read_text())
                    failures = [line for line in output.splitlines() if line.startswith("not ok ")]
                    if not failures:
                        raise RuntimeError(f"{test}: original insecure schema unexpectedly passed")
                    print(f"Before fixes: {test}: {len(failures)} expected security failures")
            sql(migration("20261110104854_secure_creator_authorization.sql"))
            sql(migration("20261110104944_require_existing_account_for_storage_access.sql"))
            if args.reapply:
                sql(migration("20261110104854_secure_creator_authorization.sql"))
                sql(migration("20261110104944_require_existing_account_for_storage_access.sql"))
            for test in tests + ["premium_creator_badge_test.sql"]:
                output = sql((SUPABASE / "tests" / test).read_text())
                if re.search(r"^not ok |^# Looks like", output, re.MULTILINE):
                    raise RuntimeError(f"{test} failed:\n{output}")
                passed = len(re.findall(r"^ok \d+", output, re.MULTILINE))
                if not passed:
                    raise RuntimeError(f"{test} produced no TAP tests:\n{output}")
                print(f"After fixes: {test}: {passed} passed")
        finally:
            if args.container:
                subprocess.run(["docker", "exec", container, "psql", "-U", "postgres", "-c",
                                f"DROP DATABASE IF EXISTS {database}"], capture_output=True)
            else:
                subprocess.run(["docker", "rm", "-f", container], capture_output=True)


if __name__ == "__main__":
    main()
