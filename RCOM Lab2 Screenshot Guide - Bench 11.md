# RCOM Lab 2 — Screenshot & capture guide

Dec 19, 2026 · @Rafael

## Before you start

Everything below is for **bench 11 (Y = 11)**: 172.16.110.0/24 (bridge110), 172.16.111.0/24 (bridge111), tux112/113/114, RC = 172.16.1.119 on the lab network (patch panel P11.24).

| Cable | Switch port |
| --- | --- |
| tux112 if\_e1 | ether2 |
| tux113 if\_e1 | ether3 |
| tux114 if\_e1 | ether4 |
| tux114 if\_e2 | ether5 |
| RC ether2 | ether6 |

- [ ] Plug in a USB stick and make a folder per experiment: `exp1/` … `exp6/`
- [ ] On each tux, run `ifconfig -a` to find the real interface names. This guide calls them `if_e1` (to the switch) and `if_e2` (tux114’s second interface): replace them with the real names. Leave the interface on 10.227.20.0/24 alone, it’s the lab management network.
- [ ] Start each tux clean: `systemctl restart networking`
- [ ] Open a serial console: cable the tux’s S0 to RS232 on the patch panel, and RS232 to the **switch** console. In GTKterm, set port `/dev/ttyS0`, 115200 baud, and log in as `admin` with a blank password.
- [ ] Reset the switch: `/system reset-configuration`, then `y`, then Enter
- [ ] Move the RS232 cable to the **router (MTIK)** console and reset it the same way

**How to take a screenshot:** PrtSc saves the whole screen, Shift+PrtSc lets you pick an area. Save each shot to the experiment’s folder.

**Every Wireshark screenshot should show three things:**

1. The packet list, with the display filter visible in the filter bar
2. One packet selected, with its Ethernet II, IP and protocol layers expanded in the details pane
3. The MAC and IP addresses visible

**File names:** `expN_tuxXXX_<what>.pcapng` for captures and `expN_<what>.png` for screenshots, e.g. `exp3_tux114_e2_ping.pcapng`, `exp3_icmp_e2.png`.

**How to read this guide:** 📦 = save a capture file, 📸 = take a screenshot.

## Exp 1 — IP network (tux113 ↔ tux114)

The goal is to show ARP resolving tux114’s MAC, then ICMP echo between the two hosts.

**Setup**

Cable tux113 if\_e1 to ether3 and tux114 if\_e1 to ether4. After the reset, every switch port is in the default `bridge`, so they can already talk.

On tux113:

```bash
ifconfig if_e1 up
ifconfig if_e1 172.16.110.1/24
```

On tux114:

```bash
ifconfig if_e1 up
ifconfig if_e1 172.16.110.254/24
```

Test it from tux113 with `ping 172.16.110.254`. Then clear the ARP entry before capturing: `arp -d 172.16.110.254`.

**Configuration**

- [ ] 📸 `exp1_ifconfig_tux113.png`: the `ifconfig` output on tux113, showing the e1 IP (172.16.110.1) and its MAC (`ether`) and the `lo` interface (for the loopback question)
- [ ] 📸 `exp1_ifconfig_tux114.png`: the same on tux114 (172.16.110.254)
- [ ] 📸 `exp1_tables_before.png`: `route -n` and `arp -a` on tux113, after one ping so the ARP table holds tux114
- [ ] 📸 `exp1_arp_deleted.png`: `arp -d 172.16.110.254` then `arp -a` showing the table is empty

**Capture**

- [ ] 📦 `exp1_tux113_ping.pcapng`: start Wireshark on tux113.e1, ping tux114 for about 5 s, stop

**Screenshots from the capture**

- [ ] 📸 `exp1_arp_request.png`: filter `arp`, select the **request**. Expand Ethernet II and ARP. Shows destination ff:ff:ff:ff:ff:ff, Type 0x0806, target MAC 00:00:00:00:00:00, and the sender and target IPs.
- [ ] 📸 `exp1_arp_reply.png`: the **reply**, unicast from tux114’s MAC to tux113’s MAC, with tux114’s MAC filled in
- [ ] 📸 `exp1_icmp_request.png`: filter `icmp`, select an echo request. Expand Ethernet II (Type 0x0800), IPv4 (Protocol 1, src/dst IP) and ICMP (Type 8).
- [ ] 📸 `exp1_icmp_reply.png`: an echo reply (ICMP Type 0) with the addresses swapped
- [ ] 📸 `exp1_frame_length.png`: expand the top **Frame** line of any packet to show “Frame Length” (98 bytes for a default ping)

## Exp 2 — Two bridges in the switch

The goal is to show two separate broadcast domains: bridge110 (tux113, tux114) and bridge111 (tux112).

**Setup**

Cable tux112 if\_e1 to ether2. On tux112:

```bash
ifconfig if_e1 up
ifconfig if_e1 172.16.111.1/24
```

On the switch (GTKterm), create the bridges and move the ports:

```
/interface bridge add name=bridge110
/interface bridge add name=bridge111
/interface bridge port remove [find interface=ether3]
/interface bridge port remove [find interface=ether4]
/interface bridge port remove [find interface=ether2]
/interface bridge port add bridge=bridge110 interface=ether3
/interface bridge port add bridge=bridge110 interface=ether4
/interface bridge port add bridge=bridge111 interface=ether2
/interface bridge port print brief
```

On tux113 and tux114, allow replies to broadcast pings: `sysctl net.ipv4.icmp_echo_ignore_broadcasts=0`

**Configuration**

- [ ] 📸 `exp2_ifconfig_tux112.png`: `ifconfig` on tux112, showing 172.16.111.1 and its MAC
- [ ] 📸 `exp2_bridges.png`: GTKterm on the switch, `/interface bridge print` showing bridge110 and bridge111
- [ ] 📸 `exp2_bridge_ports.png`: `/interface bridge port print brief`, showing ether3 and ether4 in bridge110 and ether2 in bridge111

**Capture 1: unicast pings from tux113**

- [ ] 📦 `exp2_tux113_ping.pcapng`: capture on tux113, ping tux114, then ping tux112, stop
- [ ] 📸 `exp2_ping_terminal.png`: the tux113 terminal, where ping to 172.16.110.254 works and ping to 172.16.111.1 fails (“Network is unreachable”)
- [ ] 📸 `exp2_ping_capture.png`: filter `icmp`, showing replies from tux114 only and no packets to tux112

**Capture 2: broadcast from tux113.** Start captures on all three tuxes, then run `ping -b 172.16.110.255` on tux113 for about 5 s.

- [ ] 📦 `exp2_bcast110_tux112.pcapng`, `exp2_bcast110_tux113.pcapng`, `exp2_bcast110_tux114.pcapng`
- [ ] 📸 `exp2_bcast110_tux113.png` and `exp2_bcast110_tux114.png`: filter `icmp`, select a request with destination ff:ff:ff:ff:ff:ff and IP 172.16.110.255. Echo requests should appear on both.
- [ ] 📸 `exp2_bcast110_tux112.png`: the same filter on tux112, showing **no** ICMP packets

**Capture 3: broadcast from tux112.** The same again, with `ping -b 172.16.111.255` on tux112.

- [ ] 📦 `exp2_bcast111_tux112.pcapng`, `exp2_bcast111_tux113.pcapng`, `exp2_bcast111_tux114.pcapng`
- [ ] 📸 `exp2_bcast111_tux112.png`: requests leaving tux112 with no replies, since nobody else is on bridge111
- [ ] 📸 `exp2_bcast111_tux113.png` and `exp2_bcast111_tux114.png`: empty with filter `icmp`

If the broadcast gets no replies even within bridge110, run `sysctl net.ipv4.icmp_echo_ignore_broadcasts=0` on the receivers. The requests still show up, so the answer holds either way.

## Exp 3 — tux114 as a Linux router

The goal is to show that, as a packet crosses tux114, the MAC addresses change at each hop while the IP addresses stay end to end.

**Setup**

Cable tux114 if\_e2 to ether5. On tux114:

```bash
ifconfig if_e2 up
ifconfig if_e2 172.16.111.253/24
sysctl net.ipv4.ip_forward=1
sysctl net.ipv4.icmp_echo_ignore_broadcasts=0
iptables -P FORWARD ACCEPT
iptables -F FORWARD
```

On the switch, move ether5 into bridge111:

```
/interface bridge port remove [find interface=ether5]
/interface bridge port add bridge=bridge111 interface=ether5
/interface bridge port print brief
```

On tux113, add a route to the other network through tux114:

```bash
route add -net 172.16.111.0/24 gw 172.16.110.254
```

On tux112, do the same in the other direction:

```bash
route add -net 172.16.110.0/24 gw 172.16.111.253
```

To clear ARP on all three tuxes before Capture 2, run `ip neigh flush all` on each.

**Configuration**

- [ ] 📸 `exp3_ifconfig_tux114.png`: `ifconfig` on tux114, showing e1 (172.16.110.254) and e2 (172.16.111.253), each with its own MAC
- [ ] 📸 `exp3_router_cmds.png`: the terminal with `sysctl net.ipv4.ip_forward=1`, `sysctl net.ipv4.icmp_echo_ignore_broadcasts=0`, `iptables -P FORWARD ACCEPT` and `iptables -F FORWARD`
- [ ] 📸 `exp3_bridge_ports.png`: `/interface bridge port print brief` on the switch, with ether5 (tux114.e2) now in bridge111
- [ ] 📸 `exp3_route_tux113.png`: `route -n` on tux113, with a route to 172.16.111.0/24 via 172.16.110.254
- [ ] 📸 `exp3_route_tux112.png`: `route -n` on tux112, with a route to 172.16.110.0/24 via 172.16.111.253
- [ ] 📸 `exp3_route_tux114.png`: `route -n` on tux114, showing only the two directly connected networks

**Capture 1: connectivity from tux113**

- [ ] 📦 `exp3_tux113_ping_all.pcapng`: capture on tux113, ping 172.16.110.254, 172.16.111.253 and 172.16.111.1, stop
- [ ] 📸 `exp3_ping_all.png`: filter `icmp`, with replies from all three IPs. Every packet’s destination MAC is tux114.e1, even for 111.x.

**Capture 2: tux114 on both interfaces.** Clear ARP on all three tuxes, open two Wiresharks on tux114 (e1 and e2), then ping tux112 from tux113 for about 5 s.

- [ ] 📦 `exp3_tux114_e1.pcapng` and `exp3_tux114_e2.pcapng`
- [ ] 📸 `exp3_arp_e1.png`: filter `arp` on e1. tux113 asks who has 172.16.110.254, and tux114.e1 replies.
- [ ] 📸 `exp3_arp_e2.png`: filter `arp` on e2. tux114.e2 asks who has 172.16.111.1, and tux112 replies.
- [ ] 📸 `exp3_icmp_e1.png`: one echo request on e1, with Ethernet src = tux113, dst = tux114.e1, IP 172.16.110.1 → 172.16.111.1, TTL 64
- [ ] 📸 `exp3_icmp_e2.png`: **the same packet** on e2 (match the ICMP sequence number), with Ethernet src = tux114.e2, dst = tux112, the same IPs and TTL 63

Put exp3\_icmp\_e1 and exp3\_icmp\_e2 side by side in the report. This pair is the key figure for Exp 3.

## Exp 4 — Commercial router (RC) and NAT

The goal is to show static routing on RC, the path packets take with and without ICMP redirect, and what NAT does. RC is ether1 = 172.16.1.119 (lab network) and ether2 = 172.16.111.254 (bridge111).

**Setup**

Cable RC ether1 to the lab network on patch panel port **P11.24**, and RC ether2 to switch ether6. Move the RS232 cable to the router console.

On the switch, put ether6 into bridge111:

```
/interface bridge port remove [find interface=ether6]
/interface bridge port add bridge=bridge111 interface=ether6
```

On RC (GTKterm):

```
/ip address add address=172.16.1.119/24 interface=ether1
/ip address add address=172.16.111.254/24 interface=ether2
/ip route add dst-address=0.0.0.0/0 gateway=172.16.1.254
/ip route add dst-address=172.16.110.0/24 gateway=172.16.111.253
/ip firewall nat print
```

If `/ip address print` shows a leftover default address (e.g. 192.168.88.1), remove it: `/ip address remove [find address="192.168.88.1/24"]`. If the NAT list is empty, add the masquerade rule: `/ip firewall nat add chain=srcnat action=masquerade out-interface=ether1`

On tux113, send everything else to tux114 (this covers 172.16.1.0/24):

```bash
route add default gw 172.16.110.254
```

On tux114:

```bash
route add default gw 172.16.111.254
```

On tux112 (keep the 110.0/24 route via tux114 from Exp 3):

```bash
route add default gw 172.16.111.254
```

**Configuration**

- [ ] 📸 `exp4_rc_addr.png`: GTKterm on RC, `/ip address print`
- [ ] 📸 `exp4_rc_routes.png`: `/ip route print`, with the default via 172.16.1.254 and 172.16.110.0/24 via 172.16.111.253
- [ ] 📸 `exp4_rc_nat_on.png`: `/ip firewall nat print`, with the masquerade rule on ether1 enabled
- [ ] 📸 `exp4_routes_tuxes.png`: `route -n` on tux113, tux114 and tux112 (three shots or one combined image). tux112 should have 172.16.110.0/24 via 111.253 and a default via 111.254.

**Capture 1: tux113 reaches everything**

- [ ] 📦 `exp4_tux113_ping_all.pcapng`: capture on tux113, ping 172.16.110.254, 172.16.111.253, 172.16.111.1, 172.16.111.254 and 172.16.1.119
- [ ] 📸 `exp4_ping_all.png`: filter `icmp`, with replies from every IP

**Capture 2: path via RC, redirects off.** On tux112, run `sysctl net.ipv4.conf.<e1>.accept_redirects=0` and `sysctl net.ipv4.conf.all.accept_redirects=0`, then `route del -net 172.16.110.0/24 gw 172.16.111.253` and `route add -net 172.16.110.0/24 gw 172.16.111.254`.

- [ ] 📸 `exp4_tux112_route_via_rc.png`: `route -n` on tux112, showing 110.0/24 via 111.254
- [ ] 📦 `exp4_tux112_via_rc.pcapng`: capture on tux112, ping tux113
- [ ] 📸 `exp4_via_rc_request.png`: an echo request with **destination MAC = RC ether2**, since tux112 sends to RC
- [ ] 📸 `exp4_via_rc_redirect.png`: filter `icmp.type == 5`, the **ICMP Redirect** from RC saying “use 172.16.111.253” (tux112 ignores it)
- [ ] 📸 `exp4_via_rc_reply.png`: an echo reply with **source MAC = tux114.e2**, because the reply comes back through tux114 (an asymmetric path)
- [ ] 📸 `exp4_traceroute_via_rc.png`: `traceroute 172.16.110.1` on tux112 (hops: 111.254 → 111.253 → 110.1)

**Path back via tux114.** Restore the route via 111.253 on tux112.

- [ ] 📸 `exp4_traceroute_via_tux114.png`: `traceroute 172.16.110.1` (hops: 111.253 → 110.1)

**Capture 3: redirects on.** On tux112, run `accept_redirects=1` (both sysctls), delete the route to 110.0/24 so only the default via RC remains, and flush the route cache with `ip route flush cache`.

- [ ] 📦 `exp4_tux112_redirect_on.pcapng`: capture on tux112, ping tux113
- [ ] 📸 `exp4_redirect_on.png`: the first request goes to RC’s MAC, RC sends a Redirect, then later requests go straight to tux114.e2’s MAC
- [ ] 📸 `exp4_route_get.png`: `ip route get 172.16.110.1` on tux112, showing `via 172.16.111.253` learned from the redirect
- [ ] 📸 `exp4_traceroute_redirect.png`: `traceroute 172.16.110.1` again

Restore tux112’s normal route via 111.253 before you continue.

**Capture 4: FTP server with NAT on**

- [ ] 📦 `exp4_tux113_nat_on.pcapng`: capture on tux113, `ping 172.16.1.10`
- [ ] 📸 `exp4_nat_on.png`: filter `icmp`, with requests and replies working

**Capture 5: FTP server with NAT off.** Run `/ip firewall nat disable 0` on RC.

- [ ] 📸 `exp4_rc_nat_off.png`: `/ip firewall nat print`, with the rule marked **X** (disabled)
- [ ] 📦 `exp4_tux113_nat_off.pcapng`: capture on tux113, `ping 172.16.1.10`
- [ ] 📸 `exp4_nat_off.png`: requests with no replies. Add the terminal showing 100% packet loss.
- [ ] 📸 (optional) `exp4_nat_off_rc_side.png`: capture on tux114.e2 or tux112 showing the requests do leave toward RC

Re-enable NAT afterwards (`/ip firewall nat enable 0`). Exp 5 and 6 need it.

## Exp 5 — DNS

The goal is to show the hosts using names and the DNS query/response exchange with 10.227.20.3.

**Setup**

Check that NAT is back on (`/ip firewall nat print`, no X on the rule). Then, on tux113, tux114 and tux112:

```bash
echo "nameserver 10.227.20.3" > /etc/resolv.conf
cat /etc/resolv.conf
```

Test it with `ping google.com`. Use a different name for the capture, so the answer isn’t cached.

**Configuration**

- [ ] 📸 `exp5_resolv.png`: `cat /etc/resolv.conf` on tux113, tux114 and tux112, each showing `nameserver 10.227.20.3`

**Capture**

- [ ] 📦 `exp5_tux113_dns.pcapng`: capture on tux113, `ping` a name you haven’t used yet (e.g. `ping wikipedia.org`)
- [ ] 📸 `exp5_ping_name.png`: the terminal, showing the name resolved to an IP and replies arriving
- [ ] 📸 `exp5_dns_query.png`: filter `dns`, select the **query**. Expand IPv4 (dst 10.227.20.3), UDP (dst port 53) and DNS (Transaction ID, Queries: name, type A).
- [ ] 📸 `exp5_dns_response.png`: the **response**, with the same Transaction ID, the Answers section expanded (A record with the IP, TTL) and UDP src port 53

If there’s also an AAAA query/response pair, include it in the query shot. It shows the host asking for IPv4 and IPv6 in parallel.

## Exp 6 — TCP connections (also covers Part 1)

The goal is to show the 2 TCP connections the FTP client opens, the TCP phases, ARQ, congestion control, and how two downloads share bandwidth. **Use a large file** (tens of MB or more) so slow start and the steady state are visible.

**Setup**

Copy your download code to tux113 (and tux112, for Run 2) from the USB stick or git, then compile it:

```bash
gcc -Wall -o download download.c
```

(or `make`, if you have a Makefile). Check that the network from Exp 4 and 5 is still up: `ping ftp.netlab.fe.up.pt` should resolve and reply. Pick the file first, by browsing `ftp://ftp.netlab.fe.up.pt/pub/` in a browser or with a quick test run.

For Run 2, tux112 needs the same compiled binary and the same DNS setting.

**Run 1: a single download**

- [ ] 📦 `exp6_tux113_single.pcapng`: capture on tux113, run `./download ftp://ftp.netlab.fe.up.pt/pub/<file>`, wait for it to finish, stop
- [ ] 📸 `exp6_app_output.png`: the terminal with the compile command, the app’s output (each FTP step) and `ls -l <file>`, plus `md5sum` if a checksum is available

**Screenshots: the FTP control connection** (needed for Part 1 of the report)

- [ ] 📸 `exp6_ftp_control.png`: filter `ftp`, the whole exchange in one shot: 220, USER/331, PASS/230, TYPE I, PASV/227, RETR/150, 226, QUIT/221
- [ ] 📸 `exp6_pasv.png`: the 227 response selected, with the IP and port tuple visible. Work out the port, p1 × 256 + p2, for the report.
- [ ] 📸 `exp6_flow_graph.png`: Statistics → Flow Graph, with “Limit to display filter” ticked and filter `ftp || ftp-data`

**Screenshots: TCP phases**

- [ ] 📸 `exp6_conversations.png`: Statistics → Conversations → TCP tab, showing **2 connections** (port 21 and the PASV port) with bytes and duration
- [ ] 📸 `exp6_handshake_ctrl.png`: filter `tcp.port == 21 && tcp.flags.syn == 1`, showing SYN and SYN-ACK. Include the ACK if you can, or use filter `tcp.stream == 0` and the first 3 packets.
- [ ] 📸 `exp6_handshake_data.png`: the same for the data connection (`tcp.stream == 1`, first 3 packets)
- [ ] 📸 `exp6_fin.png`: filter `tcp.flags.fin == 1`, showing the FIN/ACK closing both connections

**Screenshots: ARQ**

- [ ] 📸 `exp6_tcp_header.png`: one data packet with the TCP layer expanded: Sequence Number, Acknowledgment Number, flags, Window, and the \[SEQ/ACK analysis\] block
- [ ] 📸 `exp6_acks.png`: a few ACKs from tux113 to the server, showing the ACK number climbing
- [ ] 📸 `exp6_analysis_flags.png`: filter `tcp.analysis.flags`, listing retransmissions, dup ACKs and window updates. If it’s empty, screenshot it anyway: “no losses” is a result too.

**Screenshots: congestion control.** Select a data-connection packet first, so the graphs pick that stream.

- [ ] 📸 `exp6_stevens.png`: Statistics → TCP Stream Graphs → Stevens (sequence number over time). The steepening curve at the start is slow start.
- [ ] 📸 `exp6_throughput.png`: TCP Stream Graphs → Throughput
- [ ] 📸 `exp6_window.png`: TCP Stream Graphs → Window Scaling (shows the receive window)
- [ ] 📸 `exp6_io_single.png`: Statistics → I/O Graph, interval 100 ms, Y axis in bits/s

**Run 2: two parallel downloads**

- [ ] 📦 `exp6_tux113_parallel.pcapng` and `exp6_tux112_parallel.pcapng`: capture on tux113 and tux112, start the download on tux113, start the same download on tux112 about halfway through, stop when both finish
- [ ] 📸 `exp6_io_parallel.png`: I/O Graph of the **tux113** capture, with throughput falling when tux112 starts and recovering when it ends. This is the main figure for the last question.
- [ ] 📸 `exp6_io_parallel_tux112.png`: I/O Graph of the tux112 capture, showing it ramp up from slow start
- [ ] 📸 `exp6_throughput_parallel.png`: TCP Stream Graphs → Throughput on tux113’s data connection in the parallel capture

Write down roughly when tux112 started (the capture’s elapsed time), so you can mark it on the graph in the report.

## Before you leave

- [ ] Every `.pcapng` and `.png` file is copied to the USB stick (count them against this guide)
- [ ] One USB file sanity-checked: open a `.pcapng` on another machine, or check the file sizes aren’t 0
- [ ] Final configs saved in one text file, ready to rebuild Exp 6 for the demo: switch bridges and ports, tux IPs and routes, tux114 sysctl and iptables, RC addresses, routes and NAT
- [ ] The MAC address of every interface noted in a small table (tux112.e1, tux113.e1, tux114.e1, tux114.e2, RC ether1, RC ether2), so the report’s figures can label them
