import json, urllib.request, time, sys

BASE="http://localhost:9515"
def jreq(path, body=None, method="POST"):
    h={"Content-Type":"application/json"}
    data=json.dumps(body).encode() if body else None
    r=urllib.request.urlopen(urllib.request.Request(f"{BASE}{path}", data=data, headers=h, method=method))
    return json.loads(r.read())

def wait_chrome(timeout=120):
    start=time.time()
    while time.time()-start < timeout:
        try:
            r=jreq("/status")
            v=r["value"]["build"]["version"]
            print("chrome", v.split()[0])
            return True
        except Exception:
            pass
        time.sleep(2)
    print("chrome not ready"); return False

print("waiting chrome...")
if not wait_chrome():
    sys.exit(1)

cap={"alwaysMatch":{"goog:chromeOptions":{"args":["--no-sandbox","--disable-gpu","--window-size=428,926","--user-data-dir=C:\\\\ecocast-cdp"]}}}
print("creating session...")
s=jreq("/session", {"capabilities":cap})
sid=s["value"]["sessionId"]
print("session", sid)

print("navigating to app...")
jreq(f"/session/{sid}/url", {"url":"http://127.0.0.1:8090"})
time.sleep(22)

title=jreq(f"/session/{sid}/title")
print("title:", title["value"])

try:
    img=jreq(f"/session/{sid}/screenshot")
    with open("/tmp/ecocast-shot.png","wb") as f:
        f.write(bytes(img["value"], "utf-8"))
    print("screenshot saved", len(img["value"]), "bytes")
except Exception as e:
    print("screenshot failed", e)
