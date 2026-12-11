"""Serve only a fixed build-time result inside the private network."""
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

report = Path("report.json").read_bytes()
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            data = b'{"ok":true,"mode":"fixed-fixture"}'
        elif self.path == "/report":
            data = report
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
HTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8080"))), Handler).serve_forever()
