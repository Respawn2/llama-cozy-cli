#!/usr/bin/env python3
"""A tiny fake Hugging Face for testing `ai pull` / `ai search` offline.
Usage: mock_hf.py PORT   (serves on 127.0.0.1). Set HF_ENDPOINT=http://127.0.0.1:PORT."""
import json, struct, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs, unquote

def gguf(arch, size):
    key, val = b"general.architecture", arch.encode()
    head = (b"GGUF" + struct.pack("<IQQ", 3, 0, 1) + struct.pack("<Q", len(key)) + key
            + struct.pack("<I", 8) + struct.pack("<Q", len(val)) + val)
    return head + b"\0" * max(0, size - len(head))

# repo -> (downloads, likes, {file: (size, arch)})
REPOS = {
    "acme/Granite-4.2-GGUF": (12345, 42, {
        "Granite-4.2-Q2_K.gguf": (3000, "granite"),
        "Granite-4.2-Q4_K_M.gguf": (5000, "granite"),
        "Granite-4.2-Q8_0.gguf": (9000, "granite")}),
    "acme/Qwen3-VL-GGUF": (999, 7, {
        "Qwen3-VL-8B-Q8_0.gguf": (8000, "qwen3vl"),
        "mmproj-F16.gguf": (2000, "clip"),
        "mmproj-BF16.gguf": (2000, "clip")}),
    "acme/Split-GGUF": (50, 1, {
        "Big-Q4_K_M-00001-of-00002.gguf": (4000, "llama"),
        "Big-Q4_K_M-00002-of-00002.gguf": (4000, "llama"),
        "Big-Q8_0.gguf": (8000, "llama")}),
}

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body, ctype="application/json"):
        self.send_response(code); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        u = urlparse(self.path); path = unquote(u.path)
        if path == "/api/models":
            q = parse_qs(u.query).get("search", [""])[0].lower()
            if " " in q: return self.send(200, b"[]")           # like the real search: spaces don't match
            items = [{"_id": "x%d" % i, "id": r, "likes": l, "private": False, "downloads": d,
                      "tags": ["gguf"], "pipeline_tag": "text-generation", "library_name": "gguf",
                      "createdAt": "2026-01-01T00:00:00.000Z", "modelId": r}
                     for i, (r, (d, l, _)) in enumerate(REPOS.items()) if q in r.lower()]
            return self.send(200, json.dumps(items, separators=(",", ":")).encode())
        if path.startswith("/api/models/"):
            repo = path[len("/api/models/"):]
            if repo not in REPOS: return self.send(404, b"{}")
            sib = [{"rfilename": "README.md"}]
            for f, (size, _) in REPOS[repo][2].items():
                sib.append({"rfilename": f, "size": size, "blobId": "abc",
                            "lfs": {"sha256": "00", "size": size, "pointerSize": 134}})
            return self.send(200, json.dumps({"_id": "x", "id": repo, "siblings": sib}, separators=(",", ":")).encode())
        parts = path.strip("/").split("/", 4)
        if len(parts) == 5 and parts[2] == "resolve":
            repo, f = parts[0] + "/" + parts[1], parts[4]
            if repo in REPOS and f in REPOS[repo][2]:
                size, arch = REPOS[repo][2][f]
                return self.send(200, gguf(arch, size), "application/octet-stream")
        self.send(404, b"not found", "text/plain")

HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
