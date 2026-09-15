import json, urllib.request, time, sys, base64, socket, struct, threading, queue

CDPORT="9225"
APP="http://127.0.0.1:8090"

class CDPSession:
    def __init__(self, port):
        self.port=port
        self.s=None
        self.recv_buf=b""
        self.pending=queue.Queue()
        self._open()
        self.next_id=[1]

    def _open(self):
        if self.s:
            try: self.s.close()
            except: pass
        s=socket.create_connection(("localhost", self.port), timeout=15)
        s.settimeout(10)
        self.s=s
        t=threading.Thread(target=self._fwd, daemon=True)
        t.start()

    def _fwd(self):
        try:
            while True:
                data=self.s.recv(65536)
                if not data: break
                self.pending.put(data)
        except Exception:
            pass

    def _drain(self):
        try:
            while True:
                self.recv_buf+=self.pending.get_nowait()
        except queue.Empty:
            pass

    def send(self, method, params=None, idv=None):
        mid=idv or self.next_id[0]; self.next_id[0]+=1
        payload=json.dumps({"id":mid,"method":method,"params":params or {}})
        frame=struct.pack(">BI", 0x00000001, len(payload))+payload.encode()
        try:
            self.s.send(frame)
            return mid
        except Exception as e:
            print("send err", e, flush=True)
            return None

    def wait_for(self, mid, timeout=15):
        deadline=time.time()+timeout
        while time.time()<deadline:
            self._drain()
            pos=0
            while pos+4<=len(self.recv_buf):
                flength=struct.unpack(">I", self.recv_buf[pos:pos+4])[0]
                if pos+4+flength>len(self.recv_buf):
                    break
                try:
                    rep=json.loads(self.recv_buf[pos+4:pos+4+flength].decode())
                except Exception:
                    pos=pos+4+flength
                    continue
                if rep.get("id")==mid:
                    self.recv_buf=self.recv_buf[pos+4+flength:]
                    return rep
                pos=pos+4+flength
            self.recv_buf=self.recv_buf[pos:]
            try:
                self.pending.get(timeout=0.3)
            except queue.Empty:
                pass
        return {"error":"timeout"}

    def cmd(self, method, params=None, timeout=15):
        mid=self.send(method, params)
        if mid is None: return {"error":"send-failed"}
        return self.wait_for(mid, timeout)

print("opening raw CDP WebSocket session...", flush=True)
s=CDPSession(CDPORT)
print("session opened", flush=True)

print("enabling discover + Network + Page...", flush=True)
print("discover:", json.dumps(s.cmd("Target.setDiscoverTargets", {"discover":True})), flush=True)
print("net:", json.dumps(s.cmd("Network.enable")), flush=True)
print("page:", json.dumps(s.cmd("Page.enable")), flush=True)

print("creating fresh browser context...", flush=True)
ctx=s.cmd("Target.createBrowserContext")
print("ctx:", json.dumps(ctx)[:300], flush=True)
ctx_id=ctx.get("result",{}).get("browserContextId") if isinstance(ctx,dict) else None
print("ctx id:", ctx_id, flush=True)

print("creating target for app (no context fallback if no ctx)...", flush=True)
ct=s.cmd("Target.createTarget", {"url":APP,"windowId":"ecocast-qa","width":428,"height":926,"enable":True,"background":False} if not ctx_id else {"url":APP,"windowId":"ecocast-qa","width":428,"height":926,"browserContextId":ctx_id,"enable":True})
print("ct:", json.dumps(ct)[:500], flush=True)
tid=ct.get("result",{}).get("targetId") if isinstance(ct,dict) else None
if not tid:
    print("target creation failed; pages:", [(p.get('title',''), p.get('url','')[:70]) for p in s.cmd("Target.getTargets", {"type":"page"}) if p.get('type')=='page'], flush=True)
    sys.exit(1)
print("new target", tid, flush=True)

print("waiting for app target...", flush=True)
for _ in range(20):
    time.sleep(2)
    targets=s.cmd("Target.getTargets", {"type":"page"})
    app=[p for p in targets if p.get("type")=="page" and (p.get("url","").startswith("http://127.0.0.1:8090") or p.get("url","").startswith("http://localhost:8090") or p.get("url","").startswith("http://127.0.0.1:8090"))]
    if app:
        print("app target found", app[0].get("title","")[:60], app[0].get("url","")[:80], flush=True)
        w=app[0]; break
else:
    print("no app target after wait; pages:", [(p.get('title',''), p.get('url','')[:70]) for p in s.cmd("Target.getTargets", {"type":"page"}) if p.get('type')=='page'], flush=True)
    sys.exit(1)

print("app target", w.get("title","")[:60], flush=True)
for _ in range(12):
    time.sleep(2)
    t=s.cmd("Page.getFrameTitle", {"frameId":w.get("id")})
    print("title:", json.dumps(t)[:120], flush=True)
    if t.get("result",{}).get("title"):
        print("title text seen", flush=True); break

try:
    sc=s.cmd("Page.captureScreenshot", {"format":"png","fromSurface":True})
    img=base64.b64decode(sc.get("result",{}).get("data",""))
    fn="/tmp/ecocast-live.png"
    with open(fn,"wb") as f:
        f.write(img)
    print("shot saved", fn, len(img), flush=True)
except Exception as e:
    print("shot fail", e, flush=True)
    try:
        print("eval check:", json.dumps(s.cmd("Runtime.evaluate", {"expression":"document.documentElement.outerHTML.length","returnByValue":True,"returnDefaultValue":True})), flush=True)
    except Exception as e2:
        print("eval fail", e2, flush=True)

try:
    print("console:", json.dumps(s.cmd("Runtime.evaluate", {"expression":"(function(){var m=[];var o=console;['log','warn','error','info'].forEach(function(k){o[k]=function(){m.push([k,Array.from(arguments)])}});return m;})()","returnByValue":True,"returnDefaultValue":True})), flush=True)
except Exception as e:
    print("console fail", e, flush=True)
