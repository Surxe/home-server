#!/usr/bin/env python3
"""server.py [--port 8787] [--pc-port 8788] [--button-socket PATH] [--tv-file PATH]

The TV dashboard's server, for the LAN only:

  GET  /              the page
  GET  /data          the tiles (see tiles.py), and whether the PC is connected
  POST /press/<name>  a button: youtube, off or pc. Fixed actions, no parameters.

This process has no adb key. It hands the button's name to a unix socket, where
`tv-dashboard button` runs as another unit. A press counts only from the TV's address
and with the X-TV-Dashboard header, which other web pages cannot add: that needs a CORS
approval this server never gives. The Host check stops a page that points its own
name at this box.

PC mode: the PC opens one TCP connection to --pc-port and waits. An open connection
means the PC is on; a press sends it one line, "tv-mode". The PC decides what to do.
"""
import argparse
import http.server
import ipaddress
import json
import os
import socket
import threading
import time

from tiles import Tiles

PAGE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "www/index.html")
BUTTONS = ("youtube", "off", "pc")
PRESS_SECS = 3                 # ignore repeats


def private(ip):
    return ipaddress.ip_address(ip).is_private


class PC:
    """The PC's connection: the newest one counts."""

    def __init__(self, port):
        self.lock, self.conn = threading.Lock(), None
        self.listener = socket.create_server(("", port))
        threading.Thread(target=self._accept, daemon=True).start()

    def _accept(self):
        while True:
            conn, (ip, _) = self.listener.accept()
            if not private(ip):
                conn.close()
                continue
            # The kernel notices a PC that went to sleep or lost power, in under a minute.
            conn.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
            for option, value in ((socket.TCP_KEEPIDLE, 20), (socket.TCP_KEEPINTVL, 10),
                                  (socket.TCP_KEEPCNT, 3), (socket.TCP_USER_TIMEOUT, 50000)):
                conn.setsockopt(socket.IPPROTO_TCP, option, value)
            with self.lock:
                old, self.conn = self.conn, conn
            if old:
                try:
                    old.shutdown(socket.SHUT_RDWR)       # ends its _wait
                except OSError:
                    pass
            print("PC connected", flush=True)
            threading.Thread(target=self._wait, args=(conn,), daemon=True).start()

    def _wait(self, conn):
        try:
            while conn.recv(64):               # the PC has nothing to say; ignore it
                pass
        except OSError:
            pass
        with self.lock:
            if self.conn is conn:
                self.conn = None
                print("PC gone", flush=True)
        conn.close()

    def connected(self):
        return self.conn is not None

    def press(self):
        with self.lock:
            if not self.conn:
                return False
            try:
                self.conn.sendall(b"tv-mode\n")
                return True
            except OSError:
                return False


class Handler(http.server.BaseHTTPRequestHandler):
    timeout = 15                               # a silent client cannot hold a thread

    def reply(self, status, body=b"", kind="text/plain"):
        self.send_response(status)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path.split("?")[0] == "/":
            with open(PAGE, "rb") as f:
                self.reply(200, f.read(), "text/html")
        elif self.path == "/data":
            data = {**self.server.tiles.collect(), "pc": self.server.pc.connected()}
            self.reply(200, json.dumps(data).encode(), "application/json")
        else:
            self.reply(404)

    def from_tv(self):
        try:
            with open(self.server.args.tv_file) as f:
                tv = json.load(f)["ip"]
        except (OSError, ValueError, KeyError) as e:
            print("the TV's address is unknown: %r" % e, flush=True)
            return False
        return (self.client_address[0] == tv and self.headers.get("X-TV-Dashboard") == "1"
                and self.headers.get("Host") == "%s:%d" % self.connection.getsockname()[:2])

    def do_POST(self):
        name = self.path.removeprefix("/press/") if self.path.startswith("/press/") else ""
        if not self.from_tv():
            print("refused a press from %s" % self.client_address[0], flush=True)
            return self.reply(403)
        if name not in BUTTONS:
            return self.reply(404)
        if not self.server.may_press():
            return self.reply(429)
        print("pressed: %s" % name, flush=True)
        if name == "pc" and not self.server.pc.press():
            return self.reply(503)
        try:
            with socket.socket(socket.AF_UNIX) as s:
                s.settimeout(5)
                s.connect(self.server.args.button_socket)
                s.sendall(name.encode() + b"\n")
        except OSError as e:
            print("button socket: %s" % e, flush=True)
            return self.reply(503)
        self.reply(202)

    def log_message(self, *args):
        pass                                   # a page that polls would fill the journal


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, args):
        self.args, self.tiles, self.pc = args, Tiles(), PC(args.pc_port)
        self.press_lock, self.pressed_at = threading.Lock(), 0
        super().__init__(("", args.port), Handler)

    def verify_request(self, request, client_address):
        return private(client_address[0])

    def may_press(self):
        with self.press_lock:
            now = time.monotonic()
            if self.pressed_at and now - self.pressed_at < PRESS_SECS:
                return False
            self.pressed_at = now
            return True


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description="The TV dashboard's server.")
    ap.add_argument("--port", type=int, default=8787)
    ap.add_argument("--pc-port", type=int, default=8788)
    ap.add_argument("--button-socket", default="/run/hs-tv-dashboard-button.sock")
    ap.add_argument("--tv-file", default=os.path.expanduser("~/.local/state/tv-dashboard/tv.json"))
    Server(ap.parse_args()).serve_forever()
