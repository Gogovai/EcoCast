import json, urllib.request, time, sys, base64

CDPORT="9225"
APP="http://127.0.0.1:8090"

def cd_post(method, params=None, id=1):
    data=json.dumps({"id":id,"method":method,"params":params or {}}).encode()
    req=urllib.request.Request(f"http://localhost:{CDPORT}/json", data=data, method="POST")
    req.add_header("Content-Type","application/json")
    try:
        r=urllib.request.urlopen(req, timeout=12)
        return json.loads(r.read())
    except Exception as e:
        print("cd err", method, e, flush=True)
        return {"error": str(e)}

print("enabling discover + Network + Page...", flush=True)
print("discover:", json.dumps(cd_post("Target.setDiscoverTargets", {"discover":True}))[:150], flush=True)
print("net:", json.dumps(cd_post("Network.enable"))[:120], flush=True)
print("page:", json.dumps(cd_post("Page.enable"))[:120], flush=True)

print("creating fresh browser context for an isolated app window...", flush=True)
ctx=cd_post("Target.createBrowserContext")
if isinstance(ctx, list):
    print("ctx returned list, no context created", flush=True)
    sys.exit(1)
ctx_id=ctx.get("result",{}).get("browserContextId") if isinstance(ctx, dict) else None
print("ctx id:", ctx_id, flush=True)
if not ctx_id:
    print("no browser context; cannot create isolated target", flush=True)
    sys.exit(1)

print("creating app target in fresh context...", flush=True)
r=cd_post("Target.createTarget", {"url":APP,"windowId":"ecocast-qa","width":428,"height":926,"browserContextId":ctx_id,"enable":True})
print("createTarget:", json.dumps(r)[:500], flush=True)
tid=r.get("result",{}).get("targetId") if isinstance(r, dict) else None
if not tid:
    print("create target failed; pages:", [(p.get('title',''), p.get('url','')[:70]) for p in (cd_post("Target.getTargets") or []) if p.get('type')=='page'], flush=True)
    sys.exit(1)
print("new target", tid, flush=True)

for _ in range(20):
    time.sleep(2)
    w=next((p for p in (cd_post("Target.getTargets") or []) if p.get("type")=="page" and p.get("id")==tid), None)
    if w:
        print("app target found", w.get("title","")[:60], w.get("url","")[:80], flush=True)
        break
else:
    print("no app target after create; pages:", [(p.get('title',''), p.get('url','')[:70]) for p in (cd_post("Target.getTargets") or []) if p.get('type')=='page'], flush=True)
    sys.exit(1)

print("app target", w.get("title","")[:60], flush=True)
for _ in range(12):
    time.sleep(2)
    try:
        t=urllib.request.urlopen(f"http://localhost:{CDPORT}/json/{w['id']}/title", timeout=8).read()
        print("title ep:", t[:120], flush=True)
        if b"EcoCast" in t.upper() or b"sign" in t.lower() or b"login" in t.lower():
            print("title text seen", flush=True); break
    except Exception as e:
        print("title ep fail", e, flush=True)

try:
    img=urllib.request.urlopen(f"http://localhost:{CDPORT}/screenshot/{w['id']}", timeout=15).read()
    fn="/tmp/ecocast-live.png"
    with open(fn,"wb") as f:
        f.write(img)
    print("shot saved", fn, len(img), flush=True)
except Exception as e:
    print("direct shot fail", e, flush=True)
    try:
        r=cd_post("Runtime.evaluate", {"expression":"document.documentElement.outerHTML.length","returnByValue":True})
        print("eval check:", json.dumps(r)[:300], flush=True)
    except Exception as e2:
        print("eval fail", e2, flush=True)

try:
    c=cd_post("Runtime.evaluate", {"expression":"(function(){var m=[];var o=console;['log','warn','error','info'].forEach(function(k){o[k]=function(){m.push([k,Array.from(arguments)])}});return m;})()","returnByValue":True})
    print("console:", json.dumps(c)[:600], flush=True)
except Exception as e:
    print("console fail", e, flush=True)
