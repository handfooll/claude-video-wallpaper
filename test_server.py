"""Self-check for serve.py: full GET, ranges, suffix range, 404, CORS. Run: python3 -I test_server.py"""
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

here = os.path.dirname(os.path.abspath(__file__))
data = bytes(range(256)) * 40  # 10240 bytes
with tempfile.NamedTemporaryFile(suffix=".mp4", delete=False) as f:
    f.write(data)
port = 18787
token = "ab" * 16
p = subprocess.Popen([sys.executable, "-I", os.path.join(here, "serve.py"), f.name, str(port), token])
try:
    url = f"http://127.0.0.1:{port}/{token}.mp4"
    for _ in range(50):
        try:
            urllib.request.urlopen(url).read(1)
            break
        except OSError:
            time.sleep(0.1)

    def get(rng=None, origin=None, u=url):
        r = urllib.request.Request(u)
        if rng:
            r.add_header("Range", rng)
        if origin:
            r.add_header("Origin", origin)
        return urllib.request.urlopen(r)

    r = get()
    assert r.status == 200 and r.read() == data
    r = get("bytes=10-19")
    assert r.status == 206 and r.read() == data[10:20], "range"
    assert r.headers["Content-Range"] == f"bytes 10-19/{len(data)}"
    r = get("bytes=10000-")
    assert r.read() == data[10000:], "open range"
    r = get("bytes=-5")
    assert r.read() == data[-5:], "suffix range"
    assert get(origin="https://claude.ai").headers["Access-Control-Allow-Origin"] == "https://claude.ai"
    assert get(origin="https://evil.example").headers.get("Access-Control-Allow-Origin") is None
    r = urllib.request.Request(url, headers={"Host": "evil.example"})
    try:
        urllib.request.urlopen(r)
        raise AssertionError("expected 403 for foreign Host")
    except urllib.error.HTTPError as e:
        assert e.code == 403
    for bad in ("/etc/passwd", "/video.mp4", "/" + "cd" * 16 + ".mp4"):
        try:
            get(u=f"http://127.0.0.1:{port}{bad}")
            raise AssertionError("expected 404 for " + bad)
        except urllib.error.HTTPError as e:
            assert e.code == 404
    try:
        get(u=f"http://127.0.0.1:{port}/etc/passwd")
        raise AssertionError("expected 404")
    except urllib.error.HTTPError as e:
        assert e.code == 404
    try:
        get("bytes=99999-")
        raise AssertionError("expected 416")
    except urllib.error.HTTPError as e:
        assert e.code == 416
    print("serve.py OK")
finally:
    p.terminate()
    os.unlink(f.name)
