/*
 * logsave: the whole console -- everything the loader's log gets: the kernel's lines, the jobs' stderr -- kept in a
 * file of this boot's on the data volume (2026-12-03; the owner: "find a place to keep the logs, they are cut off every
 * day"). The log handed back to the loader keeps a run's first 256 KB and its last 1 MB only (the kernel's
 * osfmk/arm64/loader_return.c), so the middle of a long run -- a daemon's start, the test one came for -- was lost.
 * This reads the console through the kernel's kern.hakios.conslog (bsd/dev/hakios.usb.c) from its first character on
 * and appends it to
 *
 *     /private/var/log/hakios/console-YYYYMMDD-HHMMSS.log      (the time this started, near the boot's)
 *
 * at most LOG_CAP bytes each; past DIR_CAP in all the oldest files go. On the PC: tools/phonelogs.py fetches what it
 * does not have yet (over Wi-Fi or the cable, while iOS runs; files of earlier boots at any later boot).
 *
 * Only where /private/var is the kept data volume (HFS+): a /private/var in memory would only fill memory -- unless
 * logsave=2. logsave=0: off. A kernel without kern.hakios.conslog: nothing to do, it ends.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <time.h>
#include <unistd.h>

#define LOG_DIR         "/private/var/log/hakios"
#define LOG_CAP         (256ull << 20)          /* one boot's file at most */
#define DIR_CAP         (1024ull << 20)         /* all of them together */
#define CHUNK           (256 * 1024)            /* what the kernel gives in one call at most (CONSLOG_MAX) */
#define MAX_FILES       512

struct conslog_head {                           /* (hakios.usb.c: struct hakios_conslog_head) */
	uint64_t first, total;
};

static void
say(const char *fmt, ...) __attribute__((format(printf, 1, 2)));

static void
say(const char *fmt, ...)
{
	va_list ap;

	va_start(ap, fmt);
	printf("logsave: ");
	vprintf(fmt, ap);
	va_end(ap);
	fflush(stdout);
}

/* the value of boot-arg NAME= (-1: not given) */
static long
boot_value(const char *name)
{
	char args[2048] = "";
	size_t len = sizeof(args) - 1, n = strlen(name);

	if (sysctlbyname("kern.bootargs", args, &len, NULL, 0) != 0) {
		return -1;
	}
	for (const char *p = args; (p = strstr(p, name)) != NULL; p += n) {
		if ((p == args || p[-1] == ' ') && p[n] == '=') {
			return strtol(p + n + 1, NULL, 0);
		}
	}
	return -1;
}

static int
by_name(const void *a, const void *b)
{
	return strcmp(*(char *const *)a, *(char *const *)b);
}

/* the oldest files out until the others and a new one's worst case fit in DIR_CAP (names sort by time) */
static void
make_room(void)
{
	char *names[MAX_FILES];
	unsigned long long sizes[MAX_FILES], total = 0;
	int count = 0;
	DIR *d = opendir(LOG_DIR);
	struct dirent *e;

	if (d == NULL) {
		return;
	}
	while ((e = readdir(d)) != NULL && count < MAX_FILES) {
		char path[1024];
		struct stat st;

		if (strncmp(e->d_name, "console-", 8) != 0) {
			continue;
		}
		snprintf(path, sizeof(path), "%s/%s", LOG_DIR, e->d_name);
		if (stat(path, &st) != 0 || !S_ISREG(st.st_mode)) {
			continue;
		}
		names[count] = strdup(e->d_name);
		sizes[count] = (unsigned long long)st.st_size;
		total += sizes[count];
		count++;
	}
	closedir(d);
	/* (sizes go with names: sort pairs by name) */
	for (int i = 1; i < count; i++) {
		for (int j = i; j > 0 && by_name(&names[j - 1], &names[j]) > 0; j--) {
			char *t = names[j]; names[j] = names[j - 1]; names[j - 1] = t;
			unsigned long long s = sizes[j]; sizes[j] = sizes[j - 1]; sizes[j - 1] = s;
		}
	}
	for (int i = 0; i < count && total + LOG_CAP > DIR_CAP; i++) {
		char path[1024];

		snprintf(path, sizeof(path), "%s/%s", LOG_DIR, names[i]);
		if (unlink(path) == 0) {
			say("%s removed (%llu MB): the files of earlier boots past %llu MB in all\n", names[i], sizes[i] >> 20,
			    DIR_CAP >> 20);
			total -= sizes[i];
		}
	}
	for (int i = 0; i < count; i++) {
		free(names[i]);
	}
}

/*
 * Between the reader (main: the kernel's console into memory) and the writer (into the file, with the fsyncs): a ring
 * of RING bytes, its totals in and out. A disk that stalls for seconds costs nothing until RING is full; past that the
 * newest characters are dropped and said so in the file.
 */
#define RING            (16u << 20)
static char *ring;
static uint64_t ring_in, ring_out, ring_dropped;
static pthread_mutex_t ring_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t ring_more = PTHREAD_COND_INITIALIZER;
static int out_fd;
static pthread_t writer;

static void
ring_put(const char *p, size_t n)
{
	pthread_mutex_lock(&ring_lock);
	if (ring_in - ring_out + n > RING) {
		ring_dropped += n;
	} else {
		for (size_t done = 0; done < n;) {
			size_t at = (size_t)(ring_in % RING), piece = n - done < RING - at ? n - done : RING - at;

			memcpy(ring + at, p + done, piece);
			done += piece;
			ring_in += piece;
		}
	}
	pthread_cond_signal(&ring_more);
	pthread_mutex_unlock(&ring_lock);
}

static void *
write_out(void *arg)
{
	const char *path = arg;
	uint64_t written = 0;
	time_t synced = time(NULL);

	for (;;) {
		uint64_t dropped;
		size_t at, n;
		struct timespec until;

		pthread_mutex_lock(&ring_lock);
		clock_gettime(CLOCK_REALTIME, &until);
		until.tv_sec += 2;
		while (ring_in == ring_out && ring_dropped == 0) {
			if (pthread_cond_timedwait(&ring_more, &ring_lock, &until) != 0) {
				break;
			}
		}
		dropped = ring_dropped;
		ring_dropped = 0;
		at = (size_t)(ring_out % RING);
		n = (size_t)(ring_in - ring_out);
		if (n > RING - at) {
			n = RING - at;                           /* (up to the ring's end; the rest next time) */
		}
		pthread_mutex_unlock(&ring_lock);
		if (dropped != 0) {
			char note[128];
			int k = snprintf(note, sizeof(note), "\n[logsave: %llu characters dropped: the disk was slower]\n",
			    (unsigned long long)dropped);

			write(out_fd, note, (size_t)k);
		}
		if (n != 0) {
			if (write(out_fd, ring + at, n) != (ssize_t)n) {
				say("%s: %s: stopping\n", path, strerror(errno));
				exit(1);
			}
			written += n;
			pthread_mutex_lock(&ring_lock);
			ring_out += n;
			pthread_mutex_unlock(&ring_lock);
		}
		if (written >= LOG_CAP) {
			static const char full[] = "\n[logsave: this boot's file is full (LOG_CAP): the rest is not kept]\n";

			write(out_fd, full, sizeof(full) - 1);
			fsync(out_fd);
			say("%s is full (%llu MB): stopped keeping\n", path, LOG_CAP >> 20);
			for (;;) {
				pause();                         /* (ending would only have launchd start it again) */
			}
		}
		if (time(NULL) - synced >= 2) {
			fsync(out_fd);                           /* what a sudden end of the run would lose: ~2 s */
			synced = time(NULL);
		}
	}
	return NULL;
}

int
main(void)
{
	long arg = boot_value("logsave");
	struct statfs fs;
	struct conslog_head *head;
	char path[1024], stamp[32], *buf;
	uint64_t pos = 0;
	size_t len;
	time_t now = time(NULL);
	struct tm tm;
	int fd;

	if (arg == 0) {
		say("logsave=0: off\n");
		return 0;
	}
	len = 0;
	if (sysctlbyname("kern.hakios.conslog", NULL, &len, NULL, 0) != 0 && errno == ENOENT) {
		say("this kernel has no kern.hakios.conslog: nothing to keep\n");
		return 0;
	}
	if (statfs("/private/var", &fs) != 0 || (strcmp(fs.f_fstypename, "hfs") != 0 && arg != 2)) {
		say("/private/var is not the kept data volume (%s): the console is not kept (logsave=2: anyway)\n",
		    fs.f_fstypename);
		return 0;
	}
	mkdir("/private/var/log", 0755);
	mkdir(LOG_DIR, 0755);
	make_room();
	localtime_r(&now, &tm);
	strftime(stamp, sizeof(stamp), "%Y%m%d-%H%M%S", &tm);
	snprintf(path, sizeof(path), "%s/console-%s.log", LOG_DIR, stamp);
	fd = open(path, O_WRONLY | O_CREAT | O_APPEND | O_EXCL, 0644);
	if (fd < 0) {
		say("%s: %s\n", path, strerror(errno));
		return 1;
	}
	out_fd = fd;
	ring = malloc(RING);
	buf = malloc(sizeof(*head) + CHUNK);
	if (ring == NULL || buf == NULL) {
		return 1;
	}
	head = (struct conslog_head *)buf;
	say("the console into %s (at most %llu MB; %llu MB for all boots' together)\n", path, LOG_CAP >> 20,
	    DIR_CAP >> 20);
	if (pthread_create(&writer, NULL, write_out, path) != 0) {
		say("no writer thread: %s\n", strerror(errno));
		return 1;
	}
	/*
	 * The reader: only from the kernel into memory, never waiting for the disk (run 115804 lost 172 KB in a burst of
	 * the boot while one thread wrote and fsync'ed: the kernel's tee ran over meanwhile).
	 */
	for (;;) {
		uint64_t n;

		len = sizeof(*head) + CHUNK;
		if (sysctlbyname("kern.hakios.conslog", buf, &len, &pos, sizeof(pos)) != 0 || len < sizeof(*head)) {
			sleep(1);
			continue;
		}
		n = len - sizeof(*head);
		if (head->first > pos) {
			char note[128];
			int k = snprintf(note, sizeof(note), "\n[logsave: %llu characters lost here: written faster than read]\n",
			    (unsigned long long)(head->first - pos));

			ring_put(note, (size_t)k);
		}
		if (n != 0) {
			ring_put(buf + sizeof(*head), (size_t)n);
		}
		pos = head->first + n;
		if (pos < head->total) {
			continue;                                /* more there already */
		}
		usleep(100000);
	}
}
