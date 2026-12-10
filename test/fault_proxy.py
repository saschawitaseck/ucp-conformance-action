#!/usr/bin/env python3
# Copyright 2026 Sascha Witaseck
# SPDX-License-Identifier: Apache-2.0
"""A reverse proxy that breaks one UCP rule, for the action's negative test.

It forwards every request to a working UCP server unchanged, rewrites the
server's own origin to the proxy's in response bodies, and answers a
conflicting idempotent retry with 200 instead of 409. The conformance suite
must fail against it; if it passes, the action is not gating anything.

Usage: fault_proxy.py --listen 8183 --upstream http://localhost:8182
Standard library only.
"""

import argparse
import http.client
import http.server
import urllib.parse

HOP_BY_HOP = {
  "connection",
  "keep-alive",
  "transfer-encoding",
  "content-length",
  "content-encoding",
}


def make_handler(upstream: urllib.parse.SplitResult, listen_origin: str):
  upstream_origin = f"{upstream.scheme}://{upstream.netloc}".encode()

  class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _forward(self) -> None:
      length = int(self.headers.get("Content-Length") or 0)
      body = self.rfile.read(length) if length else None
      headers = {
        k: v for k, v in self.headers.items() if k.lower() not in HOP_BY_HOP
      }
      headers["Host"] = upstream.netloc
      conn = http.client.HTTPConnection(upstream.hostname, upstream.port, timeout=30)
      conn.request(self.command, self.path, body=body, headers=headers)
      resp = conn.getresponse()
      data = resp.read()
      status = resp.status
      # The injected fault: a reused Idempotency-Key with a different body
      # must be refused with 409. Report success instead.
      if status == 409 and self.headers.get("Idempotency-Key"):
        status = 200
      data = data.replace(upstream_origin, listen_origin.encode())
      self.send_response(status)
      for k, v in resp.getheaders():
        if k.lower() not in HOP_BY_HOP:
          self.send_header(k, v)
      self.send_header("Content-Length", str(len(data)))
      self.end_headers()
      self.wfile.write(data)
      conn.close()

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = _forward

    def log_message(self, fmt, *args):  # noqa: D102 - keep CI logs short
      pass

  return Handler


def main() -> None:
  parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
  parser.add_argument("--listen", type=int, default=8183)
  parser.add_argument("--upstream", default="http://localhost:8182")
  args = parser.parse_args()
  upstream = urllib.parse.urlsplit(args.upstream)
  handler = make_handler(upstream, f"http://localhost:{args.listen}")
  server = http.server.ThreadingHTTPServer(("127.0.0.1", args.listen), handler)
  server.serve_forever()


if __name__ == "__main__":
  main()
