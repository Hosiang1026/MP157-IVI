#!/usr/bin/env python3
import json
import re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

POIS = json.loads((Path(__file__).with_name("photon_pois.json")).read_text(encoding="utf-8"))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def do_GET(self):
        u = urlparse(self.path)
        if u.path.rstrip("/") != "/api":
            self.send_response(404)
            self.end_headers()
            return
        q = (parse_qs(u.query).get("q") or [""])[0].strip()
        limit = int((parse_qs(u.query).get("limit") or ["8"])[0])
        features = []
        if q:
            for p in POIS:
                hay = f"{p['name']} {p.get('label', '')} {p.get('alias', '')}"
                ql = q.lower()
                hl = hay.lower()
                if ql in hl or (not q.isascii() and any(c in hay for c in q)):
                    features.append(
                        {
                            "type": "Feature",
                            "geometry": {
                                "type": "Point",
                                "coordinates": [p["lon"], p["lat"]],
                            },
                            "properties": {
                                "name": p["name"],
                                "city": "杭州",
                                "state": "浙江",
                            },
                        }
                    )
                    if len(features) >= limit:
                        break
        body = json.dumps({"type": "FeatureCollection", "features": features}).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 2322), Handler).serve_forever()
