/*
 * livefs_probe (2026-12-04): does iOS's own LiveFS server take this port's USB disk? The stock userfsd -- with its
 * user-space file system plugins (UserFS.framework/PlugIns: msdos, exfat, ntfs, hfs, apfs), which read a disk's raw
 * device themselves and need no lifs.kext -- is what serves a USB disk's metadata to the Files app's external-drive
 * extension on an iPhone. There diskarbitrationd hands it the disk, found as an IOMedia; this port's USB disk is only
 * /dev/usbdisk0sN (bsd/dev/hakios.usbmsc.c), no IOMedia. This asks userfsd directly, as diskarbitrationd would
 * (UserFS.framework's LiveFSUSBLocalStorageClient, the entitlement com.apple.private.LiveFS.connection), and says
 * what it answers. Read only: loading a volume reads the disk.
 *
 * Every call to userfsd gets TIMEOUT seconds on a thread of its own: run 000459's synchronous loadVolumes never
 * answered, and the probe held the phone's command channel (usbsh) until the run ended. On a timeout this says so and
 * ends.
 *
 * usage: livefs_probe [DISK TYPE]...     e.g. livefs_probe usbdisk0s2 msdos usbdisk0s3 ntfs
 */
#import <Foundation/Foundation.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

#define TIMEOUT 20

static const char *
str(id o)
{
	return o == nil ? "(nil)" : [[o description] UTF8String];
}

/* the block on a thread of its own, TIMEOUT seconds for it; true if it came back */
static bool
within(const char *what, void (^work)(void))
{
	dispatch_semaphore_t done = dispatch_semaphore_create(0);

	dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
		work();
		dispatch_semaphore_signal(done);
	});
	if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, TIMEOUT * NSEC_PER_SEC)) != 0) {
		printf("%s: no answer from userfsd in %d s\n", what, TIMEOUT);
		fflush(stdout);
		return false;
	}
	return true;
}

int
main(int argc, char **argv)
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		if (dlopen("/System/Library/PrivateFrameworks/UserFS.framework/UserFS", RTLD_NOW) == NULL) {
			printf("livefs_probe: no UserFS.framework: %s\n", dlerror());
			return 1;
		}
		Class client_class = NSClassFromString(@"LiveFSUSBLocalStorageClient");

		if (client_class == Nil) {
			printf("livefs_probe: no LiveFSUSBLocalStorageClient\n");
			return 1;
		}
		__block id client = nil;

		if (!within("newManager", ^{ client = ((id (*)(id, SEL))objc_msgSend)(client_class, @selector(newManager)); })) {
			exit(2);
		}
		printf("client: %s\n", str(client));
		void (^list)(const char *) = ^(const char *when) {
			__block NSArray *volumes = nil;
			__block id answer = nil;

			if (!within("volumes:", ^{ answer = ((id (*)(id, SEL, id *))objc_msgSend)(client, @selector(volumes:), &volumes); })) {
				exit(2);
			}
			printf("volumes %s: %s (answer %s)\n", when, str(volumes), str(answer));
			for (id v in volumes) {
				__block id name = nil, conn = nil;
				__block NSError *e1 = nil, *e2 = nil;

				(void)within("getVolumeName:", ^{
					name = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(client, @selector(getVolumeName:withError:), v, &e1);
					conn = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(client, @selector(getConnectionForVolume:withError:),
					    v, &e2);
				});
				printf("  volume %s: name %s (error %s), connection %s (error %s)\n", str(v), str(name), str(e1), str(conn),
				    str(e2));
			}
		};
		list("before");
		for (int i = 1; i + 1 < argc; i += 2) {
			NSString *disk = @(argv[i]), *type = @(argv[i + 1]);
			__block id result = nil;
			__block NSError *e = nil;

			/*
			 * The synchronous form: it makes the reply block userfsd's protocol wants. (An asynchronous call with a
			 * block of our own types was refused by userfsd's NSXPC, run 012545: "incompatible reply block signature
			 * for addDisk:fileSystemType:reply:".)
			 */
			if (!within("loadVolumes:", ^{
				result = ((id (*)(id, SEL, id, id, NSError **))objc_msgSend)(client, @selector(loadVolumes:ofType:withError:),
				    disk, type, &e);
			})) {
				continue;
			}
			printf("loadVolumes:%s ofType:%s -> %s (error %s)\n", argv[i], argv[i + 1], str(result), str(e));
		}
		list("after");
	}
	return 0;
}
