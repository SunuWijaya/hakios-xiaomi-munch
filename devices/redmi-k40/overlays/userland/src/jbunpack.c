/*
 * jbunpack ARCHIVE.tar.xz DIR: the package manager's prefix unpacked into DIR (2026-12-02; init runs it, src/init.c).
 *
 * The prefix (tools/mk-jb.sh's Procursus bootstrap with Sileo, 124 MB) travels in the small root image packed
 * (build.sh JB_ROOT=1: jb.tar.xz, 23 MB): the image sits in RAM below the system image, and unpacked it did not fit
 * there (74 MB against the 59 MB between the kernel's end and the resident image's start). xz is read with iOS's own
 * libcompression (COMPRESSION_LZMA, the xz container); the tar is GNU's (long names in 'L' and 'K' entries), as
 * build.sh makes it. Files, directories, symbolic and hard links, with their owners and modes -- set-user-ID too, set
 * after the owner -- and nothing above DIR: a name with ".." in it is refused.
 */
#include <compression.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static unsigned long files, dirs, links;

static uint64_t
octal(const unsigned char *p, size_t n)
{
	uint64_t v = 0;

	for (size_t i = 0; i < n && p[i] != 0 && p[i] != ' '; i++) {
		if (p[i] >= '0' && p[i] <= '7') {
			v = v * 8 + (p[i] - '0');
		}
	}
	return v;
}

static int
safe(const char *name)
{
	return name[0] != '/' && strstr(name, "../") == NULL && strcmp(name, "..") != 0 &&
	       (strlen(name) < 3 || strcmp(name + strlen(name) - 3, "/..") != 0);
}

/* the parts of DIR/NAME that are missing, as directories (an archive lists a directory before its contents, mostly) */
static void
parents(char *path)
{
	for (char *p = path + 1; *p; p++) {
		if (*p == '/') {
			*p = 0;
			mkdir(path, 0755);
			*p = '/';
		}
	}
}

/* the decompressed stream, a bufferful at a time */
static compression_stream zs;
static int in_fd;
static uint8_t in_buf[1 << 16], out_buf[1 << 18];
static size_t out_have, out_at;
static int in_done, out_done;

static int
fill(void)
{
	if (out_at < out_have) {
		return 1;
	}
	out_at = out_have = 0;
	while (!out_done && out_have == 0) {
		compression_status st;

		if (zs.src_size == 0 && !in_done) {
			ssize_t got = read(in_fd, in_buf, sizeof(in_buf));

			if (got < 0) {
				return 0;
			}
			if (got == 0) {
				in_done = 1;
			}
			zs.src_ptr = in_buf;
			zs.src_size = (size_t)got;
		}
		zs.dst_ptr = out_buf;
		zs.dst_size = sizeof(out_buf);
		st = compression_stream_process(&zs, in_done ? COMPRESSION_STREAM_FINALIZE : 0);
		if (st == COMPRESSION_STATUS_ERROR) {
			fprintf(stderr, "jbunpack: the xz stream is damaged\n");
			return 0;
		}
		out_have = sizeof(out_buf) - zs.dst_size;
		if (st == COMPRESSION_STATUS_END) {
			out_done = 1;
		}
	}
	return out_have > 0;
}

/* exactly n bytes into p (p NULL: skipped) */
static int
take(void *p, uint64_t n)
{
	while (n > 0) {
		size_t k;

		if (!fill()) {
			return 0;
		}
		k = out_have - out_at;
		if (k > n) {
			k = (size_t)n;
		}
		if (p != NULL) {
			memcpy(p, out_buf + out_at, k);
			p = (uint8_t *)p + k;
		}
		out_at += k;
		n -= k;
	}
	return 1;
}

/* n bytes of the stream into fd */
static int
take_to(int fd, uint64_t n)
{
	while (n > 0) {
		size_t k;

		if (!fill()) {
			return 0;
		}
		k = out_have - out_at;
		if (k > n) {
			k = (size_t)n;
		}
		if (write(fd, out_buf + out_at, k) != (ssize_t)k) {
			return 0;
		}
		out_at += k;
		n -= k;
	}
	return 1;
}

int
main(int argc, char **argv)
{
	char longname[4096] = "", longlink[4096] = "";
	unsigned char h[512];

	if (argc != 3) {
		fprintf(stderr, "usage: jbunpack ARCHIVE.tar.xz DIR\n");
		return 2;
	}
	if ((in_fd = open(argv[1], O_RDONLY)) < 0) {
		fprintf(stderr, "jbunpack: %s: %s\n", argv[1], strerror(errno));
		return 1;
	}
	if (compression_stream_init(&zs, COMPRESSION_STREAM_DECODE, COMPRESSION_LZMA) != COMPRESSION_STATUS_OK) {
		fprintf(stderr, "jbunpack: no xz decoder (libcompression)\n");
		return 1;
	}
	mkdir(argv[2], 0755);
	for (;;) {
		char name[4200], linkto[4200], path[8400], target[8400];
		uint64_t size, pad;
		unsigned mode, uid, gid;
		int type, zero = 1;

		if (!take(h, sizeof(h))) {
			break;          /* (the end, without the two zero blocks: some writers) */
		}
		for (int i = 0; i < 512 && zero; i++) {
			zero = h[i] == 0;
		}
		if (zero) {
			break;
		}
		type = h[156];
		size = octal(h + 124, 12);
		pad = (512 - size % 512) % 512;
		mode = (unsigned)octal(h + 100, 8) & 07777;
		uid = (unsigned)octal(h + 108, 8);
		gid = (unsigned)octal(h + 116, 8);
		if (type == 'L' || type == 'K') {
			char *into = type == 'L' ? longname : longlink;

			if (size >= sizeof(longname) || !take(into, size) || !take(NULL, pad)) {
				fprintf(stderr, "jbunpack: a long name of %llu bytes\n", (unsigned long long)size);
				return 1;
			}
			into[size] = 0;
			continue;
		}
		if (longname[0]) {
			snprintf(name, sizeof(name), "%s", longname);
		} else {
			snprintf(name, sizeof(name), "%.100s", (const char *)h);
		}
		if (longlink[0]) {
			snprintf(linkto, sizeof(linkto), "%s", longlink);
		} else {
			snprintf(linkto, sizeof(linkto), "%.100s", (const char *)h + 157);
		}
		longname[0] = longlink[0] = 0;
		{
			char *n = name;
			size_t len;

			while (n[0] == '.' && n[1] == '/') {
				n += 2;
			}
			memmove(name, n, strlen(n) + 1);
			len = strlen(name);
			while (len > 0 && name[len - 1] == '/') {
				name[--len] = 0;
			}
		}
		if (name[0] == 0 || strcmp(name, ".") == 0) {
			if (type == '5') {
				chown(argv[2], uid, gid);
				chmod(argv[2], mode);
			}
			if (!take(NULL, size + pad)) {
				break;
			}
			continue;
		}
		if (!safe(name)) {
			fprintf(stderr, "jbunpack: %s: outside the directory, refused\n", name);
			if (!take(NULL, size + pad)) {
				break;
			}
			continue;
		}
		snprintf(path, sizeof(path), "%s/%s", argv[2], name);
		parents(path);
		if (type == '5') {
			if (mkdir(path, 0700) != 0 && errno != EEXIST) {
				fprintf(stderr, "jbunpack: %s: %s\n", path, strerror(errno));
			}
			chown(path, uid, gid);
			chmod(path, mode);
			dirs++;
		} else if (type == '2') {
			unlink(path);
			if (symlink(linkto, path) != 0) {
				fprintf(stderr, "jbunpack: %s -> %s: %s\n", path, linkto, strerror(errno));
			}
			lchown(path, uid, gid);
			links++;
		} else if (type == '1') {
			if (!safe(linkto)) {
				fprintf(stderr, "jbunpack: %s: a link outside the directory, refused\n", name);
			} else {
				snprintf(target, sizeof(target), "%s/%s", argv[2], linkto);
				unlink(path);
				if (link(target, path) != 0) {
					fprintf(stderr, "jbunpack: %s => %s: %s\n", path, target, strerror(errno));
				}
				links++;
			}
		} else if (type == '0' || type == 0 || type == '7') {
			int fd;

			unlink(path);
			fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
			if (fd < 0) {
				fprintf(stderr, "jbunpack: %s: %s\n", path, strerror(errno));
				if (!take(NULL, size + pad)) {
					break;
				}
				continue;
			}
			if (!take_to(fd, size)) {
				fprintf(stderr, "jbunpack: %s: cut short\n", path);
				close(fd);
				return 1;
			}
			/* (the owner first: a change of owner clears set-user-ID) */
			fchown(fd, uid, gid);
			fchmod(fd, mode);
			close(fd);
			files++;
			if (!take(NULL, pad)) {
				break;
			}
			continue;
		}
		if (!take(NULL, size + pad)) {
			break;
		}
	}
	compression_stream_destroy(&zs);
	close(in_fd);
	printf("jbunpack: %lu files, %lu directories, %lu links into %s\n", files, dirs, links, argv[2]);
	return files > 0 ? 0 : 1;
}
