// fdopen() and hstrerror() are not ISO C: ask glibc for them even with -std=c99
#define _DEFAULT_SOURCE

#include "ftp.h"

#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <netdb.h>
#include <netinet/in.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

#define SOCKET_TIMEOUT_S 15 // give up if the server is silent for this long

int ftp_resolve(const char *host, char *ip, size_t ipSize) {
    struct hostent *h = gethostbyname(host);

    if (h == NULL) {
        fprintf(stderr, "gethostbyname(\"%s\"): %s\n", host, hstrerror(h_errno));
        return -1;
    }
    if (h->h_addrtype != AF_INET || h->h_addr_list[0] == NULL) {
        fprintf(stderr, "gethostbyname(\"%s\"): no IPv4 address\n", host);
        return -1;
    }

    // h_addr_list[0] is the first address, already in network byte order
    const char *text = inet_ntoa(*(struct in_addr *) h->h_addr_list[0]);
    if (strlen(text) >= ipSize) return -1;
    strcpy(ip, text);
    return 0;
}

int ftp_connect(const char *ip, int port) {
    struct sockaddr_in server;
    memset(&server, 0, sizeof(server));
    server.sin_family = AF_INET;
    server.sin_port = htons((unsigned short) port); // host -> network byte order
    if (inet_pton(AF_INET, ip, &server.sin_addr) != 1) {
        fprintf(stderr, "Invalid IPv4 address \"%s\"\n", ip);
        return -1;
    }

    int fd = socket(AF_INET, SOCK_STREAM, 0); // SOCK_STREAM = TCP
    if (fd < 0) {
        perror("socket");
        return -1;
    }

    struct timeval timeout = {.tv_sec = SOCKET_TIMEOUT_S, .tv_usec = 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));

    // TCP three-way handshake (SYN, SYN-ACK, ACK) happens here
    if (connect(fd, (struct sockaddr *) &server, sizeof(server)) < 0) {
        fprintf(stderr, "connect(%s:%d): %s\n", ip, port, strerror(errno));
        close(fd);
        return -1;
    }
    return fd;
}

int ftp_open(FtpControl *ctrl, const char *ip, int port) {
    ctrl->lastLine[0] = '\0';
    ctrl->in = NULL;
    ctrl->fd = ftp_connect(ip, port);
    if (ctrl->fd < 0) return -1;

    // A FILE* over the socket lets us read the reply line by line
    ctrl->in = fdopen(ctrl->fd, "r");
    if (ctrl->in == NULL) {
        perror("fdopen");
        close(ctrl->fd);
        ctrl->fd = -1;
        return -1;
    }
    return 0;
}

// Reads one line without its CRLF. Lines longer than the buffer are cut short.
static int read_line(FILE *in, char *buf, size_t size) {
    if (fgets(buf, (int) size, in) == NULL) return -1;

    size_t len = strlen(buf);
    if (len > 0 && buf[len - 1] != '\n') {
        int c;
        while ((c = fgetc(in)) != EOF && c != '\n')
            ; // drop the rest of an over-long line
    }
    buf[strcspn(buf, "\r\n")] = '\0';
    return 0;
}

// Replies (RFC 959, 4.2):
//   single line: "xyz text"
//   multi-line:  "xyz-text" ... any lines ... "xyz text"  (same code + space ends it)
int ftp_read_reply(FtpControl *ctrl) {
    char line[FTP_LINE_MAX];

    if (read_line(ctrl->in, line, sizeof(line)) < 0) {
        fprintf(stderr, "Connection closed or timed out while waiting for a reply\n");
        return -1;
    }
    printf("< %s\n", line);

    if (!isdigit((unsigned char) line[0]) || !isdigit((unsigned char) line[1]) ||
        !isdigit((unsigned char) line[2])) {
        fprintf(stderr, "Malformed reply: \"%s\"\n", line);
        return -1;
    }
    char code[4] = {line[0], line[1], line[2], '\0'};

    if (line[3] == '-') {
        for (;;) {
            if (read_line(ctrl->in, line, sizeof(line)) < 0) {
                fprintf(stderr, "Connection closed in the middle of a multi-line reply\n");
                return -1;
            }
            printf("< %s\n", line);
            if (strncmp(line, code, 3) == 0 && (line[3] == ' ' || line[3] == '\0')) break;
        }
    }

    snprintf(ctrl->lastLine, sizeof(ctrl->lastLine), "%s", line);
    return atoi(code);
}

static int write_all(int fd, const char *buf, size_t len) {
    while (len > 0) {
        ssize_t n = write(fd, buf, len);
        if (n < 0) {
            if (errno == EINTR) continue;
            perror("write");
            return -1;
        }
        buf += n;
        len -= (size_t) n;
    }
    return 0;
}

int ftp_command(FtpControl *ctrl, const char *cmd, const char *arg) {
    char msg[FTP_LINE_MAX];
    int len = arg ? snprintf(msg, sizeof(msg), "%s %s\r\n", cmd, arg)
                  : snprintf(msg, sizeof(msg), "%s\r\n", cmd);

    if (len < 0 || (size_t) len >= sizeof(msg)) {
        fprintf(stderr, "Command %s is too long\n", cmd);
        return -1;
    }

    if (strcmp(cmd, "PASS") == 0) printf("> PASS ****\n");
    else printf("> %.*s\n", len - 2, msg); // without the CRLF

    if (write_all(ctrl->fd, msg, (size_t) len) < 0) return -1;
    return ftp_read_reply(ctrl);
}

int ftp_parse_pasv(const char *reply, char *ip, size_t ipSize, int *port) {
    // Numbers start after '(' ; RFC 959 does not require the parentheses,
    // so fall back to the first digit after the reply code.
    const char *p = strchr(reply, '(');
    if (p != NULL) p++;
    else
        for (p = reply + 3; *p != '\0' && !isdigit((unsigned char) *p); p++)
            ;

    int h1, h2, h3, h4, p1, p2;
    if (sscanf(p, "%d,%d,%d,%d,%d,%d", &h1, &h2, &h3, &h4, &p1, &p2) != 6 ||
        h1 < 0 || h1 > 255 || h2 < 0 || h2 > 255 || h3 < 0 || h3 > 255 ||
        h4 < 0 || h4 > 255 || p1 < 0 || p1 > 255 || p2 < 0 || p2 > 255) {
        fprintf(stderr, "Cannot parse passive mode reply: \"%s\"\n", reply);
        return -1;
    }

    snprintf(ip, ipSize, "%d.%d.%d.%d", h1, h2, h3, h4);
    *port = p1 * 256 + p2; // port is sent as two bytes, most significant first
    return 0;
}

void ftp_close(FtpControl *ctrl) {
    if (ctrl->in != NULL) fclose(ctrl->in); // also closes ctrl->fd
    else if (ctrl->fd >= 0) close(ctrl->fd);
    ctrl->in = NULL;
    ctrl->fd = -1;
}
