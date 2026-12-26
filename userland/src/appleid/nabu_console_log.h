/* Console mirror for munch Apple ID diagnostics.
 * Writes one line to /dev/console with os_log %{public}/%{private} qualifiers
 * normalized to plain printf conversions. Only lengths, statuses, paths,
 * header names and presence flags are logged; never account values or tokens.
 */
#ifndef NABU_CONSOLE_LOG_H
#define NABU_CONSOLE_LOG_H
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static void nabu_console_log(const char *prefix, const char *fmt, ...) {
    char clean[1024];
    size_t j = 0;
    for (size_t i = 0; fmt && fmt[i] && j + 2 < sizeof(clean); ++i) {
        if (fmt[i] == '%' && fmt[i + 1] == '{') {
            const char *close = strchr(fmt + i + 2, '}');
            if (close) {
                i = (size_t)(close - fmt);
                if (fmt[i + 1] == '@') {
                    clean[j++] = 'p';
                    ++i;
                } else {
                    clean[j++] = '%';
                }
                continue;
            }
        }
        if (fmt[i] == '%' && fmt[i + 1] == '@') {
            clean[j++] = '%';
            clean[j++] = 'p';
            ++i;
            continue;
        }
        if (fmt[i] == '%' && fmt[i + 1] == '%') {
            clean[j++] = '%';
            clean[j++] = '%';
            ++i;
            continue;
        }
        clean[j++] = fmt[i];
    }
    clean[j] = '\0';

    char msg[1400];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(msg, sizeof(msg), clean, ap);
    va_end(ap);

    int fd = open("/dev/console", O_WRONLY | O_NOCTTY | O_CLOEXEC);
    if (fd < 0) return;
    char line[1664];
    size_t mlen = strlen(msg);
    int n = snprintf(line, sizeof(line), "%s%s%s", prefix, msg,
                     (mlen && msg[mlen - 1] == '\n') ? "" : "\n");
    if (n > 0) {
        size_t len = (size_t)n < sizeof(line) ? (size_t)n : sizeof(line) - 1;
        size_t off = 0;
        while (off < len) {
            ssize_t w = write(fd, line + off, len - off);
            if (w <= 0) break;
            off += (size_t)w;
        }
    }
    close(fd);
}
#endif
