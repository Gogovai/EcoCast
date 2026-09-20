#!/usr/bin/env python3
"""E2E verification of the Podbean call-in state machine over PostgREST.

Creates 11 real users via the auth admin API, runs every RPC with real JWTs,
asserts the state machine transitions end-to-end, then cleans up all data.
Temp script - run once, then delete.
"""
import json, os, sys, time, urllib.request, urllib.error

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
sys.stderr.reconfigure(encoding="utf-8", errors="replace")

URL = os.environ["SUPABASE_URL"].rstrip("/")
ANON = os.environ["SUPABASE_ANON_KEY"]
SERVICE = os.environ["SUPABASE_SERVICE_ROLE_KEY"]  # secret: env-only, never commit
PW = "E2ePass!2026x"
TS = str(int(time.time()))

results = []
def check(name, cond, detail=""):
    results.append((name, bool(cond), detail))
    print(("PASS  " if cond else "FAIL  ") + name + ("" if cond else f"   [{detail}]"))
    return bool(cond)

def req(method, path, token=None, body=None, headers=None):
    r = urllib.request.Request(URL + path, method=method)
    # The gateway only accepts real API keys in `apikey`; user JWTs go in
    # Authorization alone (PostgREST impersonates the user from there).
    r.add_header("apikey", SERVICE if token == SERVICE else ANON)
    if token:
        r.add_header("Authorization", "Bearer " + token)
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        r.add_header("Content-Type", "application/json")
    for k, v in (headers or {}).items():
        r.add_header(k, v)
    try:
        with urllib.request.urlopen(r, data=data, timeout=30) as resp:
            raw = resp.read().decode()
            return resp.status, (json.loads(raw) if raw.strip() else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"raw": raw[:300]}

def admin_create(label):
    email = f"e2e-{label}-{TS}@example.com"
    st, body = req("POST", "/auth/v1/admin/users", token=SERVICE,
                   body={"email": email, "password": PW, "email_confirm": True})
    if st not in (200, 201):
        raise SystemExit(f"admin create failed for {email}: {st} {body}")
    uid = body["id"]
    st, body = req("POST", "/auth/v1/token?grant_type=password", body={"email": email, "password": PW})
    if st != 200:
        raise SystemExit(f"login failed for {email}: {st} {body}")
    return {"id": uid, "email": email, "jwt": body["access_token"]}

def rpc(user, name, params):
    return req("POST", f"/rest/v1/rpc/{name}", token=user["jwt"], body=params)

def svc_read(table, query):
    st, body = req("GET", f"/rest/v1/{table}?{query}", token=SERVICE)
    return st, (body if isinstance(body, list) else [])

def svc_patch(table, query, body):
    return req("PATCH", f"/rest/v1/{table}?{query}", token=SERVICE, body=body,
               headers={"Prefer": "return=minimal"})

def svc_delete(table, query):
    return req("DELETE", f"/rest/v1/{table}?{query}", token=SERVICE,
               headers={"Prefer": "return=minimal"})

def slot_states(user, room):
    st, rows = req("GET", f"/rest/v1/live_callin_slots?room_id=eq.{room}&select=slot_index,status,member_user_id&order=slot_index.asc", token=user["jwt"])
    return (st, rows) if st == 200 else (st, None)

def member(user_q, room):
    st, rows = svc_read("live_room_members", f'RoomId=eq.{room}&UserId=eq.{user_q}&select=Role,IsMuted,"LeftAt"')
    return rows[0] if st == 200 and rows else None

users = {}
created_rooms = []

def purge_room(room_id):
    for t, q in [("live_room_messages", f"RoomId=eq.{room_id}"), ("live_speaker_requests", f"room_id=eq.{room_id}"),
                 ("live_room_bans", f"room_id=eq.{room_id}"), ("live_room_presence", f'"RoomId"=eq.{room_id}'),
                 ("live_callin_slots", f"room_id=eq.{room_id}"), ("live_room_analytics", f'"RoomId"=eq.{room_id}'),
                 ("live_room_members", f'"RoomId"=eq.{room_id}')]:
        svc_delete(t, q)
    svc_delete("live_audio_rooms", f"Id=eq.{room_id}")

try:
    # ── 0. Purge leftovers from any previous run, then create accounts ─
    st, orphans = svc_read("live_audio_rooms", "Title=ilike.E2E%20Callin%20Verify*&select=\"Id\"")
    for o in orphans or []:
        print("purging leftover test room:", o["Id"])
        purge_room(o["Id"])

    users["host"] = admin_create("host")
    st, b = svc_patch("users", f"id=eq.{users['host']['id']}", {"role": "creator"})
    check("host promoted to creator (users.role)", st in (200, 204), f"{st}")
    for lbl in ["alice", "bob", "carol", "u1", "u2", "u3", "u4", "u5", "u6", "u7"]:
        users[lbl] = admin_create(lbl)
    check("11 accounts created + logged in (real JWTs)", len(users) == 11)

    # ── 1. Host opens a room → 8 seeded call-in slots ─────────────────
    st, b = rpc(users["host"], "start_live_room", {"p_title": f"E2E Callin Verify {TS}"})
    room = (b or {}).get("room_id") if isinstance(b, dict) else None
    if room:
        created_rooms.append(room)
    check("host start_live_room → ok + room_id", st == 200 and (b or {}).get("ok") is True and room, f"{st} {b}")
    st, slots = slot_states(users["alice"], room)
    check("8 call-in slots seeded, all free (readable by a listener)",
          st == 200 and isinstance(slots, list) and len(slots) == 8 and all(s["status"] == "free" for s in slots), f"{st}")

    # ── 2. Listeners join; basic chat works ───────────────────────────
    for lbl in ["alice", "bob", "carol"]:
        st, b = rpc(users[lbl], "join_live_room", {"p_room_id": room})
        check(f"{lbl} join_live_room → ok/role listener", st == 200 and (b or {}).get("role") == "listener", f"{st} {b}")

    st, b = rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "hello from alice"})
    check("send_live_message (member) → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, rows = req("GET", f'/rest/v1/live_room_messages?RoomId=eq.{room}&select=Message,"MessageType"', token=users["bob"]["jwt"])
    check("message persisted + visible to another member", st == 200 and any(m.get("Message") == "hello from alice" for m in rows or []), f"{st}")

    st, b = rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "   "})
    check("empty message rejected (empty_message)", (b or {}).get("reason") == "empty_message", f"{b}")
    st, b = rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "x" * 2001})
    check(">2000 chars rejected (message_too_long)", (b or {}).get("reason") == "message_too_long", f"{b}")
    st, b = rpc(users["u5"], "send_live_message", {"p_room_id": room, "p_message": "ghost"})  # never joined
    check("non-member send rejected (not_member)", (b or {}).get("reason") == "not_member", f"{b}")

    # ── 3. Call-in request flow: request → dedupe → cancel → re-request ─
    st, b = rpc(users["alice"], "request_to_speak", {"p_room_id": room})
    check("alice request_to_speak → ok (explicit, no auto-request)", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, slots = slot_states(users["alice"], room)
    held = [s for s in (slots or []) if s["status"] == "held"]
    check("slot ledger: exactly 1 held, owned by alice",
          len(held) == 1 and held[0]["member_user_id"] == users["alice"]["id"], f"{slots}")
    st, rows = svc_read("live_speaker_requests", f"room_id=eq.{room}&user_id=eq.{users['alice']['id']}&select=id,status")
    req_id = rows[0]["id"] if st == 200 and rows else None
    check("request row persisted as pending", req_id and rows[0]["status"] == "pending", f"{rows}")
    st, b = rpc(users["alice"], "request_to_speak", {"p_room_id": room})
    check("duplicate request rejected (already_pending)", (b or {}).get("reason") == "already_pending", f"{b}")
    st, b = rpc(users["alice"], "cancel_speaker_request", {"p_room_id": room})
    check("alice withdraws → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, slots = slot_states(users["alice"], room)
    check("withdraw released the seat (all free)", all(s["status"] == "free" for s in slots or []), f"{slots}")
    st, rows = svc_read("live_speaker_requests", f"room_id=eq.{room}&user_id=eq.{users['alice']['id']}&select=status&order=created_at.desc")
    check("request row moved to cancelled", isinstance(rows, list) and rows and rows[0]["status"] == "cancelled", f"{rows}")

    # ── 4. Host approval puts alice on stage ──────────────────────────
    st, b = rpc(users["alice"], "request_to_speak", {"p_room_id": room})
    st, rows = svc_read("live_speaker_requests", f"room_id=eq.{room}&user_id=eq.{users['alice']['id']}&status=eq.pending&select=id")
    req_id = rows[0]["id"] if st == 200 and rows else None
    st, b = rpc(users["bob"], "approve_speaker_request", {"p_room_id": room, "p_request_id": req_id})
    check("non-host approve rejected (not_authorized)", (b or {}).get("reason") == "not_authorized", f"{b}")
    st, b = rpc(users["host"], "approve_speaker_request", {"p_room_id": room, "p_request_id": req_id})
    check("host approve_speaker_request → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    m = member(users["alice"]["id"], room)
    check("alice member role promoted to speaker, unmuted", m and m["Role"] == "speaker" and m["IsMuted"] is False, f"{m}")
    st, slots = slot_states(users["alice"], room)
    occ = [s for s in (slots or []) if s["status"] == "occupied"]
    check("seat now occupied by alice", len(occ) == 1 and occ[0]["member_user_id"] == users["alice"]["id"], f"{slots}")
    st, rows = svc_read("live_audio_rooms", f'Id=eq.{room}&select="SpeakerCount"')
    check("room SpeakerCount advanced", rows and rows[0]["SpeakerCount"] == 2, f"{rows}")  # host + alice

    # ── 5. Reject flow keeps bob a listener ───────────────────────────
    st, b = rpc(users["bob"], "request_to_speak", {"p_room_id": room})
    st, rows = svc_read("live_speaker_requests", f"room_id=eq.{room}&user_id=eq.{users['bob']['id']}&status=eq.pending&select=id")
    bob_req = rows[0]["id"] if st == 200 and rows else None
    st, b = rpc(users["host"], "reject_speaker_request", {"p_room_id": room, "p_request_id": bob_req})
    check("host reject_speaker_request → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    m = member(users["bob"]["id"], room)
    check("bob stays listener after rejection", m and m["Role"] == "listener", f"{m}")
    st, rows = svc_read("live_speaker_requests", f"id=eq.{bob_req}&select=status")
    check("request row moved to rejected", isinstance(rows, list) and rows and rows[0]["status"] == "rejected", f"{rows}")

    # ── 6. Stage controls: mute / disconnect / invite / set_member_role ─
    st, b = rpc(users["host"], "mute_speaker", {"p_room_id": room, "p_user_id": users["alice"]["id"], "p_muted": True})
    check("host mute_speaker(alice) → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    check("alice IsMuted=true", (member(users["alice"]["id"], room) or {}).get("IsMuted") is True)
    st, b = rpc(users["host"], "mute_speaker", {"p_room_id": room, "p_user_id": users["alice"]["id"], "p_muted": False})
    check("host unmute → IsMuted=false", (member(users["alice"]["id"], room) or {}).get("IsMuted") is False, f"{b}")
    st, b = rpc(users["bob"], "invite_speaker", {"p_room_id": room, "p_user_id": users["carol"]["id"]})
    check("non-host invite rejected (not_authorized)", (b or {}).get("reason") == "not_authorized", f"{b}")

    # ── 7. Fill the 8-seat ledger to capacity, then verify the cap ─────
    # On stage before this block: host + alice = 2 (bob was rejected).
    # Inviting u1..u6 fills the remaining 6 seats → 8 on stage (full).
    for lbl in ["u1", "u2", "u3", "u4", "u5", "u6"]:
        st, b = rpc(users["host"], "invite_speaker", {"p_room_id": room, "p_user_id": users[lbl]["id"]})
        check(f"host invite_speaker({lbl}) → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    m = member(users["u1"]["id"], room)
    check("invite created speaker membership for u1", m and m["Role"] == "speaker", f"{m}")
    st, b = rpc(users["u7"], "join_live_room", {"p_room_id": room})
    st, b = rpc(users["u7"], "request_to_speak", {"p_room_id": room})
    check("request beyond 8 seats rejected (speaker_limit)", (b or {}).get("reason") == "speaker_limit", f"{b}")
    st, b = rpc(users["host"], "invite_speaker", {"p_room_id": room, "p_user_id": users["u7"]["id"]})
    check("9th invite rejected (speaker_limit)", (b or {}).get("reason") == "speaker_limit", f"{b}")

    # ── 8. Leave / disconnect / demote free seats again ───────────────
    st, b = rpc(users["u1"], "leave_stage", {"p_room_id": room})
    check("u1 leave_stage → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    m = member(users["u1"]["id"], room)
    check("u1 back to listener", m and m["Role"] == "listener", f"{m}")
    st, b = rpc(users["host"], "disconnect_speaker", {"p_room_id": room, "p_user_id": users["u2"]["id"]})
    check("host disconnect_speaker(u2) → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, b = rpc(users["host"], "set_member_role", {"p_room_id": room, "p_user_id": users["u3"]["id"], "p_role": "listener"})
    check("host set_member_role(u3 → listener) → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, b = rpc(users["host"], "invite_speaker", {"p_room_id": room, "p_user_id": users["u7"]["id"]})
    check("seat freed by exit is reusable (invite u7 → ok)", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, rows = svc_read("live_audio_rooms", f'Id=eq.{room}&select="SpeakerCount"')
    check("SpeakerCount consistent (6 on stage)", rows and rows[0]["SpeakerCount"] == 6, f"{rows}")

    # ── 9. ChatMode = muted silences listeners AND speakers, not staff ─
    svc_patch("live_audio_rooms", f'Id=eq.{room}', {"ChatMode": "muted"})
    st, b = rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "speaker in muted room"})
    check("muted room: speaker send rejected (chat_muted)", (b or {}).get("reason") == "chat_muted", f"{b}")
    st, b = rpc(users["host"], "send_live_message", {"p_room_id": room, "p_message": "host can still post"})
    check("muted room: host exempt", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    svc_patch("live_audio_rooms", f'Id=eq.{room}', {"ChatMode": "normal"})

    # ── 10. Slow mode exempts staff, throttles listeners ──────────────
    svc_patch("live_audio_rooms", f'Id=eq.{room}', {"SlowModeEnabled": True, "SlowModeSeconds": 60})
    rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "speaker 1"})
    st, b = rpc(users["alice"], "send_live_message", {"p_room_id": room, "p_message": "speaker 2 quick"})
    check("slow mode: speaker exempt (2 quick sends ok)", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    rpc(users["carol"], "send_live_message", {"p_room_id": room, "p_message": "listener 1"})
    st, b = rpc(users["carol"], "send_live_message", {"p_room_id": room, "p_message": "listener 2 quick"})
    check("slow mode: listener throttled (slow_mode)", (b or {}).get("reason") == "slow_mode", f"{b}")
    svc_patch("live_audio_rooms", f'Id=eq.{room}', {"SlowModeEnabled": False})

    # ── 11. Muted vs banned are distinct gate results ──────────────────
    req("POST", "/rest/v1/live_room_bans", token=SERVICE,
        body={"room_id": room, "user_id": users["carol"]["id"], "reason": "muted"})
    st, b = rpc(users["carol"], "send_live_message", {"p_room_id": room, "p_message": "am I banned?"})
    check("muted user gets reason 'muted' (not banned)", (b or {}).get("reason") == "muted", f"{b}")
    svc_delete("live_room_bans", f'room_id=eq.{room}&user_id=eq.{users["carol"]["id"]}')
    req("POST", "/rest/v1/live_room_bans", token=SERVICE,
        body={"room_id": room, "user_id": users["carol"]["id"], "reason": "spam"})
    st, b = rpc(users["carol"], "send_live_message", {"p_room_id": room, "p_message": "again"})
    check("banned user gets reason 'banned'", (b or {}).get("reason") == "banned", f"{b}")
    svc_delete("live_room_bans", f'room_id=eq.{room}&user_id=eq.{users["carol"]["id"]}')

    # ── 12. Security invariants ────────────────────────────────────────
    st, b = req("POST", "/rest/v1/rpc/request_to_speak", token=ANON, body={"p_room_id": room})
    check("anon cannot call request_to_speak", st in (401, 403, 404), f"{st} {b}")
    st, b = rpc(users["bob"], "end_stale_rooms", {"p_max_age": "30 minutes"})
    check("authenticated cannot call end_stale_rooms", st in (401, 403, 404), f"{st} {b}")
    st, b = rpc(users["alice"], "end_live_room", {"p_room_id": room})
    check("non-host cannot end the room (not_authorized)", (b or {}).get("reason") == "not_authorized", f"{b}")
    st, b = req("PATCH", "/rest/v1/live_callin_slots?room_id=eq." + room, token=users["alice"]["jwt"], body={"status": "free"})
    check("direct slot mutation blocked (revoke/RLS)", st in (401, 403, 404, 405), f"{st}")

    # ── 13. Ending the room frees every seat ───────────────────────────
    st, b = rpc(users["host"], "end_live_room", {"p_room_id": room})
    check("host end_live_room → ok", st == 200 and (b or {}).get("ok") is True, f"{st} {b}")
    st, rows = svc_read("live_audio_rooms", f'Id=eq.{room}&select="Status"')
    check("room Status=ended", rows and rows[0]["Status"] == "ended", f"{rows}")
    st, slots = slot_states(users["host"], room)
    check("all 8 slots free after end", len(slots or []) == 8 and all(s["status"] == "free" for s in slots), f"{slots}")
    st, b = rpc(users["bob"], "send_live_message", {"p_room_id": room, "p_message": "after end"})
    check("chat after end rejected (not_live)", (b or {}).get("reason") == "not_live", f"{b}")

finally:
    # ── cleanup: all created data + users ─────────────────────────────
    print("\n--- cleanup ---")
    for r in created_rooms:
        purge_room(r)
        print("room deleted:", r)
    for u in users.values():
        st, _ = req("DELETE", f"/auth/v1/admin/users/{u['id']}", token=SERVICE)
        if st not in (200, 204):
            print("user delete failed:", u["email"], st)

failed = [r for r in results if not r[1]]
print(f"\n{'=' * 60}\n{len(results) - len(failed)}/{len(results)} assertions passed")
if failed:
    print("FAILED:")
    for n, _, d in failed:
        print(" -", n, f"[{d}]")
    sys.exit(1)
print("ALL E2E ASSERTIONS PASSED")
