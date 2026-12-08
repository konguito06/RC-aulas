// download ftp://[<user>:<password>@]<host>/<url-path>
//
// Downloads one file with FTP (RFC 959) in passive mode and saves it in the
// current directory. On failure it reports the phase that failed.

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "ftp.h"
#include "url.h"

#define DATA_BUF_SIZE 8192
#define PROGRESS_STEP (256 * 1024) // when the size is unknown, report every 256 KiB

static void print_progress(long long received, long long size, int done) {
    static int lastPercent = -1;
    static long long lastReported = 0;

    if (size > 0) {
        int percent = (int) (received * 100 / size);
        if (percent != lastPercent) {
            lastPercent = percent;
            printf("\rReceived %lld / %lld bytes (%d%%)", received, size, percent);
        }
    } else if (received - lastReported >= PROGRESS_STEP || done) {
        lastReported = received;
        printf("\rReceived %lld bytes", received);
    }
    if (done) printf("\n");
    fflush(stdout);
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s ftp://[<user>:<password>@]<host>/<url-path>\n", argv[0]);
        return EXIT_FAILURE;
    }

    // Writing to a socket the server already closed must return an error, not kill us
    signal(SIGPIPE, SIG_IGN);
    // Keep stdout and stderr in order even when the output is piped (e.g. to tee)
    setvbuf(stdout, NULL, _IOLBF, 0);

    Url url;
    FtpControl ctrl = {.fd = -1, .in = NULL};
    char serverIp[IP_STR_MAX], dataIp[IP_STR_MAX];
    char buf[DATA_BUF_SIZE];
    int dataPort, code, dataFd = -1;
    FILE *out = NULL;
    int fileCreated = 0;
    long long size = -1, received = 0;
    ssize_t n;
    const char *phase;

    // 1. Parse the URL
    phase = "parse URL";
    if (url_parse(argv[1], &url) < 0) goto fail;
    printf("User: %s\nHost: %s\nPort: %d\nPath: %s\nFile: %s\n\n",
           url.user, url.host, url.port, url.path, url.filename);

    // 2. Resolve the host name
    phase = "resolve host name (DNS)";
    if (ftp_resolve(url.host, serverIp, sizeof(serverIp)) < 0) goto fail;
    printf("%s -> %s\n", url.host, serverIp);

    // 3. Open the control connection and wait for the greeting
    phase = "connect to server (control connection)";
    if (ftp_open(&ctrl, serverIp, url.port) < 0) goto fail;
    printf("Control connection open on %s:%d\n\n", serverIp, url.port);
    code = ftp_read_reply(&ctrl);
    while (code == 120) code = ftp_read_reply(&ctrl); // "service ready in nnn minutes"
    if (code != FTP_SERVICE_READY) goto fail;

    // 4. Log in (some servers accept USER alone and reply 230 directly)
    phase = "login";
    code = ftp_command(&ctrl, "USER", url.user);
    if (code == FTP_NEED_PASSWORD) code = ftp_command(&ctrl, "PASS", url.password);
    if (code != FTP_LOGGED_IN) goto fail;

    // 5. Binary mode, so the file arrives byte for byte
    phase = "set binary mode";
    if (ftp_command(&ctrl, "TYPE", "I") != FTP_COMMAND_OK) goto fail;

    // File size (optional: used for progress and to check the result)
    phase = "get file size";
    code = ftp_command(&ctrl, "SIZE", url.path);
    if (code < 0) goto fail;
    if (code == FTP_FILE_STATUS) size = strtoll(ctrl.lastLine + 4, NULL, 10);

    // 6. Passive mode: the server says where to open the data connection
    phase = "enter passive mode";
    if (ftp_command(&ctrl, "PASV", NULL) != FTP_PASSIVE_MODE) goto fail;
    if (ftp_parse_pasv(ctrl.lastLine, dataIp, sizeof(dataIp), &dataPort) < 0) goto fail;

    phase = "connect to server (data connection)";
    dataFd = ftp_connect(dataIp, dataPort);
    if (dataFd < 0) goto fail;
    printf("Data connection open on %s:%d\n", dataIp, dataPort);

    // 7. Ask for the file
    phase = "request file";
    code = ftp_command(&ctrl, "RETR", url.path);
    if (code != FTP_FILE_STATUS_OK && code != FTP_DATA_CONN_ALREADY_OPEN) goto fail;

    // 8. Receive it: the server closes the data connection at the end (read() == 0)
    phase = "receive file";
    out = fopen(url.filename, "wb");
    if (out == NULL) {
        perror(url.filename);
        goto fail;
    }
    fileCreated = 1;

    while ((n = read(dataFd, buf, sizeof(buf))) > 0) {
        if (fwrite(buf, 1, (size_t) n, out) != (size_t) n) {
            perror("fwrite");
            goto fail;
        }
        received += n;
        print_progress(received, size, 0);
    }
    print_progress(received, size, 1);
    if (n < 0) {
        perror("read (data connection)");
        goto fail;
    }
    close(dataFd);
    dataFd = -1;
    if (fclose(out) != 0) {
        out = NULL;
        perror("fclose");
        goto fail;
    }
    out = NULL;

    code = ftp_read_reply(&ctrl);
    if (code != FTP_TRANSFER_COMPLETE && code != 250) goto fail;
    if (size >= 0 && received != size) {
        fprintf(stderr, "Expected %lld bytes but received %lld\n", size, received);
        goto fail;
    }

    // 9. Close the session; the file is already complete, so a bad reply here is harmless
    ftp_command(&ctrl, "QUIT", NULL);
    ftp_close(&ctrl);

    printf("\nSUCCESS: saved \"%s\" (%lld bytes)\n", url.filename, received);
    return EXIT_SUCCESS;

fail:
    fprintf(stderr, "\nFAILED in phase: %s\n", phase);
    if (out != NULL) fclose(out);
    if (fileCreated) remove(url.filename); // do not leave a partial file behind
    if (dataFd >= 0) close(dataFd);
    if (ctrl.fd >= 0) ftp_close(&ctrl);
    return EXIT_FAILURE;
}
