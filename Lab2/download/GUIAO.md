# Guião: Download Application (Lab 2, Part 1)

How the FTP client in this folder was built, split into parts.
Each part has: **goal**, **where it is in the code**, **key ideas** (likely quiz material),
**try it** (something to run) and **check yourself** (questions you should be able to answer).

```
download ftp://[<user>:<password>@]<host>/<url-path>
```

| Part | Topic | Code |
|---|---|---|
| 0 | FTP by hand with `nc` ✅ | none |
| 1 | Architecture and build | `Makefile`, `src/` |
| 2 | Parsing the URL | `url.c` → `url_parse` |
| 3 | DNS and opening a TCP connection | `ftp.c` → `ftp_resolve`, `ftp_connect` |
| 4 | Reading server replies | `ftp.c` → `read_line`, `ftp_read_reply` |
| 5 | Sending commands: login, `TYPE I`, `SIZE` | `ftp.c` → `ftp_command`; `main.c` phases 3–5 |
| 6 | Passive mode and the data connection | `ftp.c` → `ftp_parse_pasv`; `main.c` phase 6 |
| 7 | Downloading the file and closing | `main.c` phases 7–9 |
| 8 | Errors, testing and Wireshark | `main.c` → `fail:`; demo and report |

---

## Part 0: FTP by hand ✅

**Goal:** see the protocol before writing any code.

You typed `USER`, `PASS`, `TYPE I`, `PASV` and `RETR` in one terminal and received the file in another.
The program does exactly the same thing; every part below automates one piece of it.

**Check yourself**
- Why were two terminals (two TCP connections) needed?
- How did the receiving terminal know the file had ended?

---

## Part 1: Architecture and build

**Goal:** know how the program is organised (this goes in the report's "Architecture" section).

```
Lab2/download/
├── Makefile        make · make run URL=... · make clean
└── src/
    ├── url.h/.c    URL → struct Url {user, password, host, port, path, filename}
    ├── ftp.h/.c    sockets + FTP protocol: resolve, connect, read reply, send command, PASV
    └── main.c      the single use case, step by step, reporting the failing phase
```

Layers: `main.c` (what to do) → `ftp.c` (how to talk FTP over TCP) → OS sockets API.
`url.c` knows nothing about networks, and `ftp.c` knows nothing about URLs.

**Try it**
```
cd ~/Documents/UNI/RC/Lab2/download
make clean; make
./bin/download
```

**Check yourself**
- Which file would you change to support a different URL format? And to change FTP behaviour?

---

## Part 2: Parsing the URL (`url.c`)

**Goal:** turn the URL text into its parts (RFC 1738).

**Steps in `url_parse`**
1. Check the scheme is `ftp://`.
2. The first `/` after the host splits `[user:password@]host[:port]` from the path.
3. If there is an `@`, the text before it is `user:password`. Otherwise use `anonymous` / `anonymous@`.
4. Host, and an optional `:port` (default 21).
5. Path (e.g. `debian/README`); the file name is the last segment (`README`).

**Key ideas**
- `%XX` escapes are decoded (`%20` → space), as RFC 1738 requires.
- Decoded CR/LF are rejected, so a URL can't inject an extra FTP command.

**Try it**
```
./bin/download http://ftp.up.pt/x
./bin/download ftp://ftp.up.pt/debian/
./bin/download 'ftp://user:pa%40ss@no-such-host.invalid:2121/dir/my%20file.txt'
```
(The last one prints the parsed fields, then fails at DNS on purpose. Look at what `my%20file.txt` became.)

**Check yourself**
- What are the user and password when the URL has no `@`?
- Why does a path ending in `/` fail?

---

## Part 3: DNS and opening a TCP connection (`ftp_resolve`, `ftp_connect`)

**Goal:** get from a host name to a connected TCP socket.

**Steps**
1. `gethostbyname(host)` asks DNS and returns a `struct hostent`. The first address is `h_addr_list[0]`.
2. `inet_ntoa` turns it into text, e.g. `193.137.29.15`.
3. `socket(AF_INET, SOCK_STREAM, 0)`: AF_INET = IPv4, SOCK_STREAM = TCP.
4. Fill `struct sockaddr_in`: family, `htons(port)`, IP address.
5. `connect()`: this is where the TCP 3-way handshake (SYN, SYN-ACK, ACK) happens.

**Key ideas**
- **Network byte order is big endian.** `htons` = host to network short (16-bit port), `htonl` = 32-bit.
- The client doesn't call `bind()`: the OS picks a free local port for it.
- A receive timeout (`SO_RCVTIMEO`, 15 s) stops the program from hanging forever.

**Try it**
```
host ftp.up.pt
./bin/download ftp://no-such-host.invalid/x
```

**Check yourself**
- Which socket call sends the SYN?
- Why `htons(21)` and not just `21`?

---

## Part 4: Reading server replies (`read_line`, `ftp_read_reply`)

**Goal:** read one complete reply and return its 3-digit code.

**Reply format (RFC 959, section 4.2)**
```
single line:  230 Login successful.
multi-line:   220-Welcome ...          ← code + '-' : more lines follow
              any text ...
              220 (end)                ← same code + ' ' : last line
```

**Steps**
1. `fdopen(socket, "r")` lets us read the socket line by line with `fgets`.
2. Read the first line, take the code from the first 3 digits.
3. If the 4th character is `-`, keep reading until a line starts with the same code followed by a space.
4. Save the last line (Part 6 needs it for `PASV`) and return the code.

**Key ideas: what the first digit means**

| 1xx | 2xx | 3xx | 4xx | 5xx |
|---|---|---|---|---|
| preliminary (more to come) | success | need more info | temporary error | permanent error |

**Check yourself**
- Why can't you just read once with `read()` and assume that's the whole reply?
- What would go wrong with the `ftp.up.pt` greeting if you only read one line?

---

## Part 5: Sending commands (`ftp_command`; `main.c` phases 3–5)

**Goal:** send a command, then read the reply that answers it.

**Steps**
1. Build `"CMD arg\r\n"`: every command line ends with **CRLF** (`\r\n`).
2. `write()` it in full (`write_all` loops in case of a partial write).
3. Call `ftp_read_reply` and return the code.

**The commands in order**

| Command | Expected | Why |
|---|---|---|
| (connect) | `220` | server ready |
| `USER anonymous` | `331` (or `230`) | password needed |
| `PASS anonymous@` | `230` | logged in |
| `TYPE I` | `200` | binary (image) mode: bytes arrive unchanged |
| `SIZE path` | `213 <bytes>` | optional: progress and final check |

**Check yourself**
- What happens to a `.gz` file downloaded in ASCII mode (`TYPE A`)?
- Why is `SIZE` optional while `TYPE I` is not?

---

## Part 6: Passive mode and the data connection (`ftp_parse_pasv`; phase 6)

**Goal:** find out where to fetch the file from, and open the **second** TCP connection.

**Steps**
1. Send `PASV` and expect `227 Entering Passive Mode (h1,h2,h3,h4,p1,p2).`
2. IP = `h1.h2.h3.h4`, **port = p1 × 256 + p2** (the port's high and low bytes).
3. `ftp_connect(ip, port)` opens the data connection.

**Key ideas**
- **Passive mode:** the server listens and the client connects. This works through NAT and firewalls on the client side.
- **Active mode** (`PORT`): the client listens and the server connects to it from port 20. NAT and firewalls usually block this.
- Control connection = port 21 (commands and replies). Data connection = port from `PASV` (the file).

**Check yourself**
- Reply `(193,137,29,15,198,138)`: which port? (Answer: 198 × 256 + 138 = 50826.)
- Why does the lab use passive mode and not active mode?

---

## Part 7: Downloading the file and closing (`main.c` phases 7–9)

**Goal:** receive the file and end the session cleanly.

**Steps**
1. `RETR path` → `150` (or `125`): the transfer is starting.
2. Only now create the local file (so a failed `RETR` doesn't leave an empty file).
3. Loop `read(dataFd)` → `fwrite`, until **`read()` returns 0** = the server closed the data connection = end of file.
4. Close the data socket, then read `226 Transfer complete.` on the control connection.
5. If `SIZE` was known, check that received bytes = expected bytes.
6. `QUIT` → `221 Goodbye.`, close the control connection.

**Key ideas**
- `RETR` gets **two** replies: preliminary `150` before the data, and final `226` after it.
- In stream mode, end of file = the data connection closing (TCP FIN).

**Check yourself**
- Why must the client read the data connection **before** waiting for `226`?
- How many TCP connections does one download open? (This is a Part 2 / Exp 6 question too.)

---

## Part 8: Errors, testing and Wireshark

**Goal:** fail cleanly, prove it works, and collect evidence for the report.

**Error handling**
- `phase` always holds the current step. Any failure jumps to `fail:`, which prints `FAILED in phase: <phase>`,
  closes the sockets and deletes a partial file.
- `SIGPIPE` is ignored, so writing to a closed socket returns an error instead of killing the program.

**Try it**
```
./bin/download ftp://ftp.up.pt/debian/README                    # success
./bin/download 'ftp://demo:password@test.rebex.net/readme.txt'  # with user:password
./bin/download 'ftp://demo:WRONG@test.rebex.net/readme.txt'     # fails in: login
./bin/download ftp://ftp.up.pt/debian/nope.txt                  # fails in: request file
```

**For the report:** capture in Wireshark while downloading, with display filter `ftp || ftp-data`.
You'll see the control commands and replies on port 21, then the data on the `PASV` port.
For the demo in the lab, use `ftp://ftp.netlab.fe.up.pt/pub/...` (it only resolves inside FEUP).

**Check yourself**
- In the capture, which packets are the 3-way handshake of each connection?
- Which side closes the data connection first?
