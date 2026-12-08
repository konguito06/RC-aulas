#ifndef URL_H
#define URL_H

#define URL_FIELD_MAX 256
#define URL_PATH_MAX 1024

#define FTP_DEFAULT_PORT 21
#define ANONYMOUS_USER "anonymous"
#define ANONYMOUS_PASSWORD "anonymous@"

// Parts of an FTP URL (RFC 1738):
//   ftp://[<user>:<password>@]<host>[:<port>]/<url-path>
typedef struct {
    char user[URL_FIELD_MAX];
    char password[URL_FIELD_MAX];
    char host[URL_FIELD_MAX];
    int port;
    char path[URL_PATH_MAX];      // e.g. "pub/debian/README" (relative to the login directory)
    char filename[URL_FIELD_MAX]; // last segment of the path, e.g. "README"
} Url;

// Fills `url` from `text`. Without credentials it uses anonymous login.
// Returns 0 on success, -1 on error (a message is printed to stderr).
int url_parse(const char *text, Url *url);

#endif
