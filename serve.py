"""Serve one video file on 127.0.0.1 with HTTP Range support (needed for smooth looping/seeking)."""
import http.server
import os
import re
import sys

ORIGINS = ("https://claude.ai",)


def make_handler(path):
    size = os.path.getsize(path)

    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def _cors(self):
            origin = self.headers.get("Origin")
            if origin in ORIGINS:
                self.send_header("Access-Control-Allow-Origin", origin)

        def do_GET(self):
            # reject DNS-rebinding requests: only our own loopback host name is accepted
            if self.headers.get("Host") not in (f"127.0.0.1:{self.server.server_port}", f"localhost:{self.server.server_port}"):
                self.send_error(403)
                return
            if self.path.split("?")[0] != "/video.mp4":
                self.send_error(404)
                return
            start, end = 0, size - 1
            m = re.match(r"bytes=(\d*)-(\d*)$", self.headers.get("Range", ""))
            if m and (m.group(1) or m.group(2)):
                if m.group(1):
                    start = int(m.group(1))
                    end = min(int(m.group(2)), size - 1) if m.group(2) else size - 1
                else:  # suffix range: last N bytes
                    start = max(size - int(m.group(2)), 0)
                if start > end:
                    self.send_response(416)
                    self.send_header("Content-Range", f"bytes */{size}")
                    self.end_headers()
                    return
                self.send_response(206)
                self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
            else:
                self.send_response(200)
            self.send_header("Content-Type", "video/mp4")
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(end - start + 1))
            self._cors()
            self.end_headers()
            with open(path, "rb") as f:
                f.seek(start)
                left = end - start + 1
                try:
                    while left > 0:
                        chunk = f.read(min(1 << 20, left))
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                        left -= len(chunk)
                except (BrokenPipeError, ConnectionResetError):
                    pass

    return H


def main():
    path, port = sys.argv[1], int(sys.argv[2])
    if not os.path.isfile(path):
        sys.exit(f"not a file: {path}")
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), make_handler(path))
    srv.serve_forever()


if __name__ == "__main__":
    main()
