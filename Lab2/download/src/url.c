#include "url.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#define FTP_SCHEME "ftp://"

// Copies src[0..len) into dst, decoding RFC 1738 escapes such as "%20" -> ' '.
// Rejects CR and LF so a URL cannot inject extra FTP commands.
static int copy_decoded(char *dst, size_t dstSize, const char *src, size_t len) {
    size_t out = 0;

    for (size_t i = 0; i < len; i++) {
        char c = src[i];

        if (c == '%' && i + 2 < len &&
            isxdigit((unsigned char) src[i + 1]) && isxdigit((unsigned char) src[i + 2])) {
            char hex[3] = {src[i + 1], src[i + 2], '\0'};
            c = (char) strtol(hex, NULL, 16);
            i += 2;
        }
        if (c == '\r' || c == '\n') return -1;
        if (out + 1 >= dstSize) return -1;
        dst[out++] = c;
    }
    dst[out] = '\0';
    return 0;
}

static int parse_error(const char *message) {
    fprintf(stderr, "Invalid URL: %s\n", message);
    fprintf(stderr, "Expected: ftp://[<user>:<password>@]<host>/<url-path>\n");
    return -1;
}

int url_parse(const char *text, Url *url) {
    memset(url, 0, sizeof(*url));

    // 1. Scheme
    size_t schemeLen = strlen(FTP_SCHEME);
    if (strncasecmp(text, FTP_SCHEME, schemeLen) != 0)
        return parse_error("it must start with \"ftp://\"");
    const char *start = text + schemeLen;

    // 2. The first '/' separates "[user:password@]host[:port]" from the path
    const char *slash = strchr(start, '/');
    if (slash == NULL) return parse_error("missing /<url-path>");

    // 3. Optional "<user>:<password>@" (use the last '@' before the path)
    const char *hostStart = start;
    const char *at = NULL;
    for (const char *p = start; p < slash; p++)
        if (*p == '@') at = p;

    if (at != NULL) {
        const char *colon = memchr(start, ':', (size_t) (at - start));
        const char *userEnd = colon ? colon : at;

        if (userEnd == start) return parse_error("empty user name");
        if (copy_decoded(url->user, sizeof(url->user), start, (size_t) (userEnd - start)) < 0)
            return parse_error("invalid user name");
        if (colon != NULL &&
            copy_decoded(url->password, sizeof(url->password), colon + 1,
                         (size_t) (at - colon - 1)) < 0)
            return parse_error("invalid password");
        hostStart = at + 1;
    } else {
        strcpy(url->user, ANONYMOUS_USER);
        strcpy(url->password, ANONYMOUS_PASSWORD);
    }

    // 4. Host and optional ":<port>"
    const char *portColon = memchr(hostStart, ':', (size_t) (slash - hostStart));
    const char *hostEnd = portColon ? portColon : slash;
    size_t hostLen = (size_t) (hostEnd - hostStart);

    if (hostLen == 0) return parse_error("missing host");
    if (hostLen >= sizeof(url->host)) return parse_error("host name too long");
    memcpy(url->host, hostStart, hostLen);
    url->host[hostLen] = '\0';

    url->port = FTP_DEFAULT_PORT;
    if (portColon != NULL) {
        char *end;
        long port = strtol(portColon + 1, &end, 10);
        if (end == portColon + 1 || end != slash || port < 1 || port > 65535)
            return parse_error("invalid port");
        url->port = (int) port;
    }

    // 5. Path and the name the file is saved under
    const char *path = slash + 1;
    if (*path == '\0') return parse_error("missing file path after the host");
    if (copy_decoded(url->path, sizeof(url->path), path, strlen(path)) < 0)
        return parse_error("invalid or too long path");

    const char *name = strrchr(url->path, '/');
    name = name ? name + 1 : url->path;
    if (*name == '\0') return parse_error("path ends in '/', it must name a file");
    if (strlen(name) >= sizeof(url->filename)) return parse_error("file name too long");
    strcpy(url->filename, name);

    return 0;
}
