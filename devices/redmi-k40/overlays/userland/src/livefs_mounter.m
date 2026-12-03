/*
 * livefs_mounter (2026-12-04): a stand-in for iOS's livefileproviderd, for the Files app's external-drive Locations
 * (a USB disk as a Location of its own, as on an iPhone). Test images only (build.sh LIVEFS=1).
 *
 * Found in run 004504 with the debugger: the stock userfsd -- iOS's LiveFS server, which reads a USB disk with its
 * user-space file systems -- waits at its very start in -[LiveFSMountClient allMounts:], a synchronous NSXPC call to
 * com.apple.filesystems.livefileproviderd for the mounts there are. And the stock livefileproviderd exits(1) 30 ms
 * after every start: it needs the closed lifs.kext (AppleLIFSUserClient), which this kernel has not got. So userfsd
 * never served anybody.
 *
 * This answers the same Mach service with Apple's own protocol (LiveFSMounter, from LiveFS.framework, so the
 * interface is exactly theirs), every call alike for now: each reply block is called with "nothing" -- an empty
 * array or dictionary where the protocol's typed signature says NSArray/NSDictionary, nil for an NSError or any
 * other object, 0 for numbers. "No mounts, no error." Every call is logged (/private/var/tmp/hakios-livefs.log and
 * the console), to see what the clients ask; mounting a volume (a Location) comes next.
 */
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

extern const char *_protocol_getMethodTypeEncoding(Protocol *, SEL, BOOL, BOOL);

/* (Foundation's own, used to call a block through an invocation: -invoke would send a message to the target) */
@interface NSInvocation (HKPrivate)
- (void)invokeUsingIMP:(IMP)imp;
@end

/* a block's layout: its invoke function, where the block itself is the first argument */
struct hk_block {
	void *isa;
	int flags, reserved;
	void (*invoke)(void *, ...);
};

static Protocol *mounter;

static void
say(const char *format, ...)
{
	char line[1024];
	int k = snprintf(line, sizeof(line), "hakios-livefs: ");
	va_list arguments;

	va_start(arguments, format);
	k += vsnprintf(line + k, sizeof(line) - (size_t)k, format, arguments);
	va_end(arguments);
	if (k > (int)sizeof(line) - 1) {
		k = (int)sizeof(line) - 1;
	}
	fputs(line, stderr);
	int f = open("/private/var/tmp/hakios-livefs.log", O_WRONLY | O_CREAT | O_APPEND, 0644);

	if (f >= 0) {
		(void)write(f, line, (size_t)k);
		close(f);
	}
}

/* the n-th argument's (0 = the block itself) type in an extended block type "v@?@\"NSArray\"@\"NSError\"": its class
 * name for an object, else its first character */
static NSArray<NSString *> *
block_arguments(const char *ext)
{
	NSMutableArray *out = [NSMutableArray array];
	const char *p = ext;

	/* the return type first: skipped */
	if (*p != 0) {
		p++;
	}
	while (*p != 0) {
		if (p[0] == '@' && p[1] == '?') {
			[out addObject:@"@?"];
			p += 2;
			if (*p == '<') {                 /* a block's own nested signature: skipped whole */
				int depth = 0;

				do {
					depth += *p == '<' ? 1 : *p == '>' ? -1 : 0;
					p++;
				} while (*p != 0 && depth > 0);
			}
		} else if (p[0] == '@' && p[1] == '"') {
			const char *e = strchr(p + 2, '"');

			if (e == NULL) {
				break;
			}
			[out addObject:[[NSString alloc] initWithBytes:p + 2 length:(NSUInteger)(e - p - 2) encoding:NSUTF8StringEncoding]];
			p = e + 1;
		} else {
			[out addObject:[NSString stringWithFormat:@"%c", *p]];
			p++;
		}
		while (*p >= '0' && *p <= '9') {
			p++;                             /* (offsets, if any) */
		}
	}
	return out;
}

/* the extended types of the block argument number `index` (from 2) of a protocol method: "v@?@\"NSArray\"..." */
static NSString *
block_type(const char *method_ext, NSUInteger index)
{
	const char *p = method_ext;
	NSUInteger arg = 0;

	/* return type, self, _cmd, then the arguments; a block is @?<...> */
	while (*p != 0) {
		const char *start = p;

		if (p[0] == '@' && p[1] == '?') {
			p += 2;
			if (*p == '<') {
				const char *inner = p + 1;
				int depth = 0;

				do {
					depth += *p == '<' ? 1 : *p == '>' ? -1 : 0;
					p++;
				} while (*p != 0 && depth > 0);
				if (arg == index + 1) {
					return [[NSString alloc] initWithBytes:inner length:(NSUInteger)(p - 1 - inner) encoding:NSUTF8StringEncoding];
				}
			}
		} else if (p[0] == '@' && p[1] == '"') {
			const char *e = strchr(p + 2, '"');

			p = e != NULL ? e + 1 : p + 1;
		} else {
			while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' || *p == 'R' || *p == 'V') {
				p++;                     /* (qualifiers) */
			}
			if (*p == '{' || *p == '(') {
				char open = *p, close = open == '{' ? '}' : ')';
				int depth = 0;

				do {
					depth += *p == open ? 1 : *p == close ? -1 : 0;
					p++;
				} while (*p != 0 && depth > 0);
			} else if (*p == '^') {
				p++;
				if (*p != 0) {
					p++;
				}
			} else if (*p != 0) {
				p++;
			}
		}
		(void)start;
		while (*p >= '0' && *p <= '9') {
			p++;
		}
		arg++;
	}
	return nil;
}

@interface HKMounter : NSObject
@end

@implementation HKMounter

- (BOOL)conformsToProtocol:(Protocol *)protocol
{
	return protocol == mounter || [super conformsToProtocol:protocol];
}

- (BOOL)respondsToSelector:(SEL)selector
{
	return protocol_getMethodDescription(mounter, selector, YES, YES).name != NULL || [super respondsToSelector:selector];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector
{
	struct objc_method_description d = protocol_getMethodDescription(mounter, selector, YES, YES);

	if (d.types != NULL) {
		return [NSMethodSignature signatureWithObjCTypes:d.types];
	}
	return [super methodSignatureForSelector:selector];
}

- (void)forwardInvocation:(NSInvocation *)invocation
{
	SEL selector = invocation.selector;
	const char *ext = _protocol_getMethodTypeEncoding(mounter, selector, YES, YES);
	NSMethodSignature *signature = invocation.methodSignature;

	say("%s (%s)\n", sel_getName(selector), ext != NULL ? ext : "?");
	for (NSUInteger i = 2; i < signature.numberOfArguments; i++) {
		const char *t = [signature getArgumentTypeAtIndex:i];

		if (strncmp(t, "@?", 2) != 0) {
			continue;
		}
		__unsafe_unretained id block = nil;

		[invocation getArgument:&block atIndex:(NSInteger)i];
		if (block == nil) {
			continue;
		}
		NSString *btype = ext != NULL ? block_type(ext, i) : nil;
		NSArray<NSString *> *args = btype != nil ? block_arguments(btype.UTF8String) : nil;

		if (args == nil) {
			say("  %s: the reply block's types are not known: not answered\n", sel_getName(selector));
			continue;
		}
		/* the block's own signature without class names, for NSInvocation: "v@?@@..." */
		NSMutableString *plain = [NSMutableString stringWithString:@"v@?"];

		for (NSUInteger a = 1; a < args.count; a++) {
			[plain appendString:args[a].length > 1 && ![args[a] isEqualToString:@"@?"] ? @"@" : args[a]];
		}
		NSInvocation *reply = [NSInvocation invocationWithMethodSignature:[NSMethodSignature signatureWithObjCTypes:plain.UTF8String]];
		NSMutableString *said = [NSMutableString string];

		[reply retainArguments];
		reply.target = block;
		for (NSUInteger a = 1; a < args.count; a++) {
			NSString *kind = args[a];

			if (kind.length > 1 && ![kind isEqualToString:@"@?"]) {
				id value = nil;

				if ([kind hasPrefix:@"NSArray"] || [kind hasPrefix:@"NSMutableArray"]) {
					value = @[];
				} else if ([kind hasPrefix:@"NSDictionary"] || [kind hasPrefix:@"NSMutableDictionary"]) {
					value = @{};
				}
				[reply setArgument:&value atIndex:(NSInteger)a];
				[said appendFormat:@" %@=%@", kind, value == nil ? @"nil" : value];
			} else {
				uint64_t zero[4] = { 0 };

				[reply setArgument:zero atIndex:(NSInteger)a];
				[said appendFormat:@" %@=0", kind];
			}
		}
		say("  reply:%s\n", said.UTF8String);
		[reply invokeUsingIMP:(IMP)((__bridge struct hk_block *)block)->invoke];
	}
}

@end

@interface HKListenerDelegate : NSObject <NSXPCListenerDelegate>
@end

@implementation HKListenerDelegate

- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection
{
	say("a client: pid %d\n", connection.processIdentifier);
	connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:mounter];
	connection.exportedObject = [HKMounter new];
	[connection resume];
	return YES;
}

@end

int
main(void)
{
	@autoreleasepool {
		if (dlopen("/System/Library/PrivateFrameworks/LiveFS.framework/LiveFS", RTLD_NOW) == NULL) {
			say("no LiveFS.framework: %s\n", dlerror());
			return 1;
		}
		mounter = objc_getProtocol("LiveFSMounter");
		if (mounter == NULL) {
			say("no LiveFSMounter protocol in LiveFS.framework\n");
			return 1;
		}
		/* (the iOS SDK marks initWithMachServiceName: unavailable; it is there, and iOS's own daemons use it) */
		NSXPCListener *listener = ((id (*)(id, SEL, id))objc_msgSend)([NSXPCListener alloc],
		    NSSelectorFromString(@"initWithMachServiceName:"), @"com.apple.filesystems.livefileproviderd");
		HKListenerDelegate *delegate = [HKListenerDelegate new];

		listener.delegate = delegate;
		[listener resume];
		say("listening on com.apple.filesystems.livefileproviderd (LiveFSMounter: every call answered \"nothing\")\n");
		[[NSRunLoop currentRunLoop] run];
	}
	return 0;
}
