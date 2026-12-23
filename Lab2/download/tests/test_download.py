#!/usr/bin/env python3
"""End-to-end tests of bin/download against a scripted FTP server on 127.0.0.1.

Usage: python3 tests/test_download.py bin/download [wrapper command...]
e.g.   python3 tests/test_download.py bin/download valgrind -q --leak-check=full \
           --errors-for-leak-kinds=all --error-exitcode=99
Each case runs in its own temporary directory; all cases run at the same time.
"""
import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor

DATA = bytes(range(256)) * 1200  # 307200 bytes, every byte value (binary safety)


class Server(threading.Thread):
    """Serves one session. `o` overrides the default reply of a step."""

    def __init__(self, **o):
        super().__init__(daemon=True)
        self.o, self.seen = o, []
        self.ls = socket.create_server(("127.0.0.1", 0))
        self.ls.settimeout(60)
        self.port = self.ls.getsockname()[1]

    def run(self):
        try:
            self.session()
        except OSError:
            pass

    def session(self):
        o = self.o
        c, _ = self.ls.accept()
        c.settimeout(60)

        def send(text):
            raw = text.encode()
            if o.get("bytewise"):  # one TCP segment per byte
                c.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                for b in raw:
                    c.sendall(bytes([b]))
                    time.sleep(0.0005)
            else:
                c.sendall(raw)

        if o.get("silent"):
            time.sleep(25)
            return
        send(o.get("greet", "220 ready\r\n"))
        data_ls = None
        for line in c.makefile("r", newline="\r\n"):
            line = line.rstrip("\r\n")
            self.seen.append(line)
            cmd = line.split(" ")[0]
            if o.get("close_at") == cmd:
                c.shutdown(socket.SHUT_RDWR)
                return
            if cmd == "USER":
                send(o.get("user", "331 password\r\n"))
            elif cmd == "PASS":
                send(o.get("pass_", "230 ok\r\n"))
            elif cmd == "TYPE":
                send(o.get("type_", "200 ok\r\n"))
            elif cmd == "SIZE":
                send(o.get("size", f"213 {len(DATA)}\r\n"))
            elif cmd == "PASV":
                data_ls = socket.create_server(("127.0.0.1", 0))
                data_ls.settimeout(60)
                p = data_ls.getsockname()[1]
                if o.get("dead_port"):
                    data_ls.close()
                send(o.get("pasv", "227 Entering Passive Mode (127,0,0,1,{},{}).\r\n")
                     .format(p // 256, p % 256))
            elif cmd == "RETR":
                if "retr" in o:
                    send(o["retr"])
                    continue
                d, _ = data_ls.accept()
                send("150 opening\r\n")
                d.sendall(DATA[:o.get("cut", len(DATA))])
                d.close()
                send(o.get("end", "226 done\r\n"))
            elif cmd == "QUIT":
                send("221 bye\r\n")
                return


# name, server options (None = no server), URL ({p} = port), expected exit code, text expected in the output
U = "ftp://127.0.0.1:{p}/dir/f.bin"
CASES = [
    ("anonymous download", {}, U, 0, "SUCCESS"),
    ("user and password", {}, "ftp://rcom:secret@127.0.0.1:{p}/dir/f.bin", 0, "SUCCESS"),
    ("escaped %20 in path", {}, "ftp://127.0.0.1:{p}/dir/a%20b.bin", 0, "SUCCESS"),
    ("multi-line greeting", {"greet": "220-hi\r\n220-more\r\n 220 no\r\n220 ready\r\n"}, U, 0, "SUCCESS"),
    ("replies split byte by byte", {"bytewise": True}, U, 0, "SUCCESS"),
    ("two replies in one segment", {"greet": "120 wait\r\n220 ready\r\n"}, U, 0, "SUCCESS"),
    ("USER accepted without PASS", {"user": "230 ok\r\n"}, U, 0, "SUCCESS"),
    ("server without SIZE", {"size": "502 no\r\n"}, U, 0, "SUCCESS"),
    ("227 without parentheses", {"pasv": "227 Entering Passive Mode 127,0,0,1,{},{}\r\n"}, U, 0, "SUCCESS"),
    ("wrong password", {"pass_": "530 no\r\n"}, U, 1, "phase: login"),
    ("service unavailable", {"greet": "421 busy\r\n"}, U, 1, "phase: connect to server (control"),
    ("malformed reply", {"greet": "hello\r\n"}, U, 1, "Malformed reply"),
    ("malformed 227", {"pasv": "227 Passive (127,0,0,1,999,1)\r\n"}, U, 1, "phase: enter passive"),
    ("data port refused", {"dead_port": True}, U, 1, "phase: connect to server (data"),
    ("missing file (550)", {"retr": "550 no such file\r\n"}, U, 1, "phase: request file"),
    ("truncated transfer, 226", {"cut": 1000}, U, 1, "phase: receive file"),
    ("transfer aborted, 426", {"cut": 1000, "end": "426 aborted\r\n"}, U, 1, "phase: receive file"),
    ("server silent (15 s timeout)", {"silent": True}, U, 1, "timed out"),
    ("server closes after PASS", {"close_at": "PASS"}, U, 1, "phase: login"),
    ("connection refused", None, "ftp://127.0.0.1:1/f", 1, "phase: connect to server (control"),
    ("unknown host", None, "ftp://no-such-host.invalid/f", 1, "phase: resolve host name"),
    ("wrong scheme", None, "http://127.0.0.1/f", 1, "phase: parse URL"),
    ("no path", None, "ftp://127.0.0.1", 1, "phase: parse URL"),
    ("path is a directory", None, "ftp://127.0.0.1/dir/", 1, "phase: parse URL"),
    ("CR/LF injection (%0d%0a)", None, "ftp://127.0.0.1/a%0d%0aDELE%20b", 1, "phase: parse URL"),
    ("invalid port", None, "ftp://127.0.0.1:99999/f", 1, "phase: parse URL"),
    ("host longer than the buffer", None, "ftp://" + "h" * 300 + "/f", 1, "phase: parse URL"),
]


def run_case(case):
    name, opts, url, want_code, want_text = case
    srv = None
    if opts is not None:
        srv = Server(**opts)
        srv.start()
        url = url.format(p=srv.port)
    with tempfile.TemporaryDirectory() as d:
        r = subprocess.run(WRAPPER + [BINARY, url], cwd=d, capture_output=True, timeout=100)
        out = (r.stdout + r.stderr).decode(errors="replace")
        files = os.listdir(d)
        problems = []
        if r.returncode != want_code:
            problems.append(f"exit {r.returncode}, expected {want_code}")
        if want_text not in out:
            problems.append(f"missing {want_text!r}")
        if want_code == 0:
            if len(files) != 1 or open(os.path.join(d, files[0]), "rb").read() != DATA:
                problems.append("file differs from the original")
        elif files:
            problems.append(f"left files behind: {files}")
        if name.startswith("user and") and srv.seen[:2] != ["USER rcom", "PASS secret"]:
            problems.append(f"sent {srv.seen[:2]}")
        if name.startswith("escaped") and "RETR dir/a b.bin" not in srv.seen:
            problems.append(f"sent {srv.seen}")
        return name, problems, out


if __name__ == "__main__":
    BINARY, WRAPPER = os.path.abspath(sys.argv[1]), sys.argv[2:]
    with ThreadPoolExecutor(8) as pool:
        results = list(pool.map(run_case, CASES))
    failed = 0
    for name, problems, out in results:
        print(("FAIL " if problems else "ok   ") + name + ("  <- " + "; ".join(problems) if problems else ""))
        if problems:
            failed += 1
            print(out)
    print(f"{len(results) - failed}/{len(results)} passed")
    sys.exit(1 if failed else 0)
