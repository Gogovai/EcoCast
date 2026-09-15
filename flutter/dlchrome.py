import urllib.request, zipfile, io, os, sys

URL="https://storage.googleapis.com/chrome-for-testing-public/152.0.7977.82/win64/chrome-win64.zip"
DEST=os.path.abspath("C:\\ecocast-chrome-testing")
os.makedirs(DEST, exist_ok=True)
print("downloading latest chrome-for-testing...", flush=True)
data=urllib.request.urlopen(URL, timeout=240).read()
print("extracting...", flush=True)
z=zipfile.ZipFile(io.BytesIO(data))
z.extractall(DEST)
bin=os.path.join(DEST,"chrome-win64","chrome.exe")
print("chrome:", os.path.exists(bin), os.path.getsize(bin) if os.path.exists(bin) else 0, flush=True)
