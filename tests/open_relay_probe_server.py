import socketserver
import sys

data_log = sys.argv[1] if len(sys.argv) > 1 else ""


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        self.wfile.write(b"220 relay-fixture ESMTP\r\n")
        while True:
            line = self.rfile.readline(2048)
            if not line:
                return
            command = line.decode("ascii", "replace").strip()
            upper = command.upper()
            if upper.startswith("EHLO "):
                self.wfile.write(b"250-relay-fixture\r\n250 SIZE 26214400\r\n")
            elif upper.startswith("XCLIENT "):
                self.wfile.write(b"550 5.7.1 XCLIENT denied\r\n")
            elif upper.startswith("MAIL FROM:"):
                self.wfile.write(b"250 2.1.0 sender accepted\r\n")
            elif upper.startswith("RCPT TO:"):
                target = command[8:].lower()
                special = any(value in target for value in ("%", "!", "@example.com:", '"recipient@external.invalid"'))
                if target.endswith("@example.com>") and not special:
                    self.wfile.write(b"250 2.1.5 local recipient accepted\r\n")
                else:
                    self.wfile.write(b"550 5.7.1 relay denied\r\n")
            elif upper == "RSET":
                self.wfile.write(b"250 2.0.0 reset\r\n")
            elif upper == "QUIT":
                self.wfile.write(b"221 2.0.0 bye\r\n")
                return
            elif upper == "DATA":
                if data_log:
                    with open(data_log, "a", encoding="ascii") as handle:
                        handle.write("DATA\n")
                self.wfile.write(b"554 5.5.1 DATA forbidden in relay probe\r\n")
                return
            else:
                self.wfile.write(b"500 5.5.2 unsupported\r\n")


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


with Server(("127.0.0.1", 0), Handler) as server:
    print(server.server_address[1], flush=True)
    sys.stdout.flush()
    server.serve_forever()
