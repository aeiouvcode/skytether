import http.server, functools, sys
CSP = ("default-src 'self'; "
       "script-src 'self' 'wasm-unsafe-eval'; "
       "style-src 'self' 'unsafe-inline'; "
       "img-src 'self' data: blob:; "
       "connect-src 'self'; "
       "worker-src 'self' blob:; "
       "child-src 'self' blob:; "
       "base-uri 'none'; frame-ancestors 'none'")
class H(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Content-Security-Policy', CSP)
        self.send_header('X-Content-Type-Options', 'nosniff')
        super().end_headers()
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(('127.0.0.1', 8100), functools.partial(H, directory='/tmp/serve')).serve_forever()
