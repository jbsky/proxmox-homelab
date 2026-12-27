"""Un faux Immich : répond à la seule adresse que le rôle interroge."""
import http.server


class Immich(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        trouve = self.path == "/api/server/ping"
        self.send_response(200 if trouve else 404)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b'{"res":"pong"}' if trouve else b"{}")


http.server.HTTPServer(("127.0.0.1", 2283), Immich).serve_forever()
