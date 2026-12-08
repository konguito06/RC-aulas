#ifndef FTP_H
#define FTP_H

#include <stddef.h>
#include <stdio.h>

#define FTP_LINE_MAX 1024
#define IP_STR_MAX 16 // "255.255.255.255" + '\0'

// FTP reply codes used by the client (RFC 959, section 4.2)
#define FTP_DATA_CONN_ALREADY_OPEN 125
#define FTP_FILE_STATUS_OK 150
#define FTP_COMMAND_OK 200
#define FTP_FILE_STATUS 213
#define FTP_SERVICE_READY 220
#define FTP_CLOSING_CONTROL 221
#define FTP_TRANSFER_COMPLETE 226
#define FTP_PASSIVE_MODE 227
#define FTP_LOGGED_IN 230
#define FTP_NEED_PASSWORD 331

// The control connection: commands go out on `fd`, replies are read through `in`.
typedef struct {
    int fd;
    FILE *in;
    char lastLine[FTP_LINE_MAX]; // last line of the latest reply, e.g. "227 Entering..."
} FtpControl;

// DNS: host name -> dotted IPv4 address, using gethostbyname().
int ftp_resolve(const char *host, char *ip, size_t ipSize);

// Opens a TCP connection to ip:port. Returns the socket, or -1.
int ftp_connect(const char *ip, int port);

// Opens the control connection.
int ftp_open(FtpControl *ctrl, const char *ip, int port);

// Reads one reply (single- or multi-line). Returns its 3-digit code, or -1.
int ftp_read_reply(FtpControl *ctrl);

// Sends "<cmd> <arg>\r\n" (or "<cmd>\r\n" when arg is NULL) and reads the reply.
// Returns the reply code, or -1.
int ftp_command(FtpControl *ctrl, const char *cmd, const char *arg);

// Reads the data address from "227 Entering Passive Mode (h1,h2,h3,h4,p1,p2)".
int ftp_parse_pasv(const char *reply, char *ip, size_t ipSize, int *port);

// Closes the control connection.
void ftp_close(FtpControl *ctrl);

#endif
