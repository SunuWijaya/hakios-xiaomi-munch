/*
 * usbmount: a USB disk's partitions mounted where the Files app shows them (2026-12-02; boot-arg usbmsc=1, else it ends
 * at once). The kernel's hakios.usbmsc.c gives the disk as /dev/usbdisk0 and its partitions as /dev/usbdisk0sN, and
 * counts attaches and detaches in kern.hakios.usbdisk (odd: a disk is there). This follows that count: at an attach,
 * each partition whose file system this kernel reads is mounted in "On My iPhone" -- the Files app's local storage
 * (the app group group.com.apple.FileProvider.LocalStorage, its "File Provider Storage") -- as a folder "USB disk N";
 * at a detach they are unmounted (forced: the disk is gone) and the folders removed.
 *
 * What this kernel reads: HFS+ (built in; read and write with usbmsc_write=1, else read only) and APFS (the port's
 * driver: read only). exFAT, FAT32 and NTFS are iOS's file systems in user space (UserFS) over a kernel extension this
 * kernel does not have: such a partition is named in the log and left alone. Owners are ignored on the volume
 * (MNT_IGNORE_OWNERSHIP), as macOS does for an external disk: the Files app, which runs as mobile, can read all of it.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <unistd.h>

/* (the iOS SDK has no sys/disk.h: XNU's bsd/sys/disk.h has it so) */
#define DKIOCISWRITABLE _IOR('d', 29, uint32_t)

#define GROUPS          "/private/var/mobile/Containers/Shared/AppGroup"
#define LOCAL_STORAGE   "group.com.apple.FileProvider.LocalStorage"
#define FALLBACK        "/private/var/mobile/Media/USB"
#define MOBILE          501
#define MAX_PARTS       16

static char mounted[MAX_PARTS][1024];

static void
say(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

static void
say(const char *fmt, ...)
{
	va_list ap;

	va_start(ap, fmt);
	printf("usbmount: ");
	vprintf(fmt, ap);
	va_end(ap);
	fflush(stdout);
}

static int
boot_word(const char *word)
{
	char args[2048] = "";
	size_t len = sizeof(args) - 1;
	size_t n = strlen(word);

	if (sysctlbyname("kern.bootargs", args, &len, NULL, 0) != 0) {
		return 0;
	}
	for (const char *p = args; (p = strstr(p, word)) != NULL; p += n) {
		if ((p == args || p[-1] == ' ') && (p[n] == ' ' || p[n] == 0)) {
			return 1;
		}
	}
	return 0;
}

/* the Files app's local storage ("On My iPhone"), or the fallback; the result is valid until the next call */
static const char *
storage_root(void)
{
	static char root[1024];
	DIR *d = opendir(GROUPS);
	struct dirent *e;

	if (d != NULL) {
		while ((e = readdir(d)) != NULL) {
			char meta[1024], buf[4096];
			ssize_t got;
			int fd;

			if (e->d_name[0] == '.') {
				continue;
			}
			snprintf(meta, sizeof(meta), "%s/%s/.com.apple.mobile_container_manager.metadata.plist", GROUPS, e->d_name);
			if ((fd = open(meta, O_RDONLY)) < 0) {
				continue;
			}
			got = read(fd, buf, sizeof(buf));
			close(fd);
			/* (a binary property list keeps its strings as they are: the identifier is found in its bytes) */
			if (got > 0 && memmem(buf, (size_t)got, LOCAL_STORAGE, strlen(LOCAL_STORAGE)) != NULL) {
				snprintf(root, sizeof(root), "%s/%s/File Provider Storage", GROUPS, e->d_name);
				closedir(d);
				mkdir(root, 0755);
				chown(root, MOBILE, MOBILE);
				return root;
			}
		}
		closedir(d);
	}
	mkdir(FALLBACK, 0755);
	chown(FALLBACK, MOBILE, MOBILE);
	return FALLBACK;
}

static const char *
fs_of(const char *raw, int *writable)
{
	static unsigned char b[4096];
	uint32_t w = 0;
	int fd = open(raw, O_RDONLY);
	ssize_t got;

	*writable = 0;
	if (fd < 0) {
		return NULL;
	}
	got = pread(fd, b, sizeof(b), 0);
	if (ioctl(fd, DKIOCISWRITABLE, &w) == 0) {
		*writable = w != 0;
	}
	close(fd);
	if (got != (ssize_t)sizeof(b)) {
		return NULL;
	}
	if (memcmp(b + 3, "EXFAT   ", 8) == 0) {
		return "exfat";
	}
	if (memcmp(b + 3, "NTFS    ", 8) == 0) {
		return "ntfs";
	}
	if (memcmp(b + 82, "FAT32   ", 8) == 0 || memcmp(b + 54, "FAT16   ", 8) == 0 || memcmp(b + 54, "FAT12   ", 8) == 0) {
		return "msdos";
	}
	if (memcmp(b + 32, "NXSB", 4) == 0) {
		return "apfs";
	}
	if (b[1024] == 'H' && (b[1025] == '+' || b[1025] == 'X')) {
		return "hfs";
	}
	return "";
}

static void
mount_all(void)
{
	const char *root = storage_root();
	int found = 0;

	for (int p = 0; p < MAX_PARTS; p++) {
		char dev[64], raw[64], at[1024];
		const char *fs;
		struct stat st;
		int writable, r = -1;

		if (p == 0) {
			snprintf(dev, sizeof(dev), "/dev/usbdisk0");
		} else {
			snprintf(dev, sizeof(dev), "/dev/usbdisk0s%d", p);
		}
		snprintf(raw, sizeof(raw), "/dev/r%s", dev + 5);
		if (stat(dev, &st) != 0) {
			continue;
		}
		if (p == 0) {
			/* the whole disk only when it has no partitions of its own */
			struct stat s1;

			if (stat("/dev/usbdisk0s1", &s1) == 0) {
				continue;
			}
		}
		found++;
		fs = fs_of(raw, &writable);
		if (fs == NULL) {
			say("%s cannot be read\n", raw);
			continue;
		}
		if (strcmp(fs, "hfs") != 0 && strcmp(fs, "apfs") != 0) {
			say("%s: %s -- this kernel does not read it (iOS's own is in user space, UserFS): left alone\n", dev,
			    fs[0] ? fs : "a file system not known here");
			continue;
		}
		snprintf(at, sizeof(at), "%s/USB disk %d", root, p == 0 ? 1 : p);
		mkdir(at, 0755);
		chown(at, MOBILE, MOBILE);
		if (strcmp(fs, "hfs") == 0) {
			/* struct hfs_mount_args (bsd/hfs/hfs_mount.h), its device first */
			struct {
				const char *fspec;
				uint32_t uid, gid;
				uint16_t mask, pad;
				uint32_t encoding;
				int tz[2];
				int flags, journal_tbuffer_size, journal_flags, journal_disable;
			} args;

			memset(&args, 0, sizeof(args));
			args.fspec = dev;
			r = mount("hfs", at, MNT_IGNORE_OWNERSHIP | MNT_NOSUID | MNT_NODEV | MNT_NOATIME | (writable ? 0 : MNT_RDONLY),
			    &args);
		} else {
			writable = 0;
			r = mount("apfs", at, MNT_RDONLY | MNT_IGNORE_OWNERSHIP | MNT_NOSUID | MNT_NODEV, (void *)dev);
		}
		if (r != 0) {
			say("%s (%s) on %s: %s\n", dev, fs, at, strerror(errno));
			rmdir(at);
			continue;
		}
		snprintf(mounted[p], sizeof(mounted[p]), "%s", at);
		say("%s (%s) on %s, %s\n", dev, fs, at, writable ? "read and write" : "read only");
	}
	if (found == 0) {
		say("a disk is there but no /dev/usbdisk0 yet\n");
	}
}

static void
unmount_all(void)
{
	for (int p = 0; p < MAX_PARTS; p++) {
		if (mounted[p][0] == 0) {
			continue;
		}
		if (unmount(mounted[p], MNT_FORCE) != 0) {
			say("%s: unmount: %s\n", mounted[p], strerror(errno));
		} else {
			say("%s unmounted\n", mounted[p]);
		}
		rmdir(mounted[p]);
		mounted[p][0] = 0;
	}
}

int
main(void)
{
	unsigned seen = 0;

	if (!boot_word("usbmsc=1")) {
		return 0;               /* (no USB disks this run: launchd leaves it ended) */
	}
	say("watching kern.hakios.usbdisk for USB disks (HFS+ and APFS mounted in the Files app's \"On My iPhone\")\n");
	for (;;) {
		unsigned now = 0;
		size_t len = sizeof(now);

		if (sysctlbyname("kern.hakios.usbdisk", &now, &len, NULL, 0) == 0 && now != seen) {
			seen = now;
			/* (whatever happened since -- a disk out and another in within the second too -- what was mounted goes) */
			unmount_all();
			if (now & 1) {
				sleep(1);       /* (the nodes come with the count) */
				mount_all();
			}
		}
		sleep(1);
	}
}
