/*
 * corenfc_server.m -- a stand-in for iOS's nfcd, for applications' Core NFC reader sessions (NFCTagReaderSession), on
 * the K40's own NFC reader (/dev/hakios-nfc: bsd/dev/hakios.nfc.c, bsd/sys/hakios.nfc.h). The job com.hakios.corenfc
 * keeps only the stock Mach service's name, com.apple.nfcd.service.corenfc, which CoreNFC looks up; the stock nfcd
 * is not started here (mkjobs.py: it wants Apple's own NFC driver, firmware updates and the secure element).
 *
 * On by default since 2026-12-05 (the owner's word, after a bank card and a FeliCa card read through Core NFC);
 * boot-arg corenfc=0 turns it off: it exits at once, and Core NFC says reading is not available. The job is started
 * on demand (an app's first Core NFC look-up). What it serves (2026-12-05, from 20F66's CoreNFC and nfcd:
 * work/notes/corenfc-standin.md):
 *
 *   NFCHardwareManagerInterface  areFeaturesSupported: (tags yes; ISO 15693 and VAS no), queueReaderSession: (a
 *                                session object back, then didStartSession:)
 *   NFReaderSessionInterface     startPollingForTags: (HAKIOS_NFC_WAIT in 1 s rounds until a card or an end; then
 *                                didDetectTags: with one NFTagInternal -- ISO-DEP A/B as ISO 7816 with the first of
 *                                the application's select-identifiers that the card selects, FeliCa with its IDm,
 *                                PMm and first system code), connect:, transceive: (HAKIOS_NFC_XFER; a FeliCa
 *                                frame's length byte off on the way out and back on the way in), checkPresence,
 *                                disconnect / stop / restart polling, endSession: (the field off, the device closed)
 *   anything else                an error reply (NDEF sessions, ISO 15693, VAS, writing: not yet)
 *
 * The reply blocks are called with the types CoreNFC's interface gives them; each block's own signature
 * (_Block_signature) is checked against what this file passes, and a mismatch is logged and not called.
 * Read only: what an application sends is passed to the card as it is -- the same as on an iPhone, where an app's
 * APDUs reach the card; nothing here writes to the chip's configuration. Logs: the console and
 * /private/var/tmp/corenfc.log (lengths only, never a card's data).
 */
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

#include <dlfcn.h>
#include <errno.h>
#include <execinfo.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/sysctl.h>
#include <sys/ucontext.h>
#include <unistd.h>

#include "hakios.nfc.h"

extern const char *_Block_signature(void *block);
extern int proc_pidpath(int pid, void *buffer, uint32_t size);

/* what this file calls on the client's callbacks (CoreNFC's NFReaderSessionCallbacks / NFSessionCallbackInterface) */
@protocol CNClientCallbacks
- (void)didStartSession:(NSError *)error;
- (void)didDetectTags:(NSArray *)tags connectedTagIndex:(unsigned long long)index;
- (void)didUIControllerInvalidate:(NSError *)error;
@end

/* CoreNFC's interface classes answer +interface with their NSXPCInterface */
@interface NSObject (CNInterface)
+ (NSXPCInterface *)interface;
@end

static FILE *logfile;

static void say(const char *format, ...) __printflike(1, 2);

static void
say(const char *format, ...)
{
	char line[600];
	va_list list;

	va_start(list, format);
	vsnprintf(line, sizeof(line), format, list);
	va_end(list);
	fprintf(stderr, "corenfc: %s\n", line);
	if (logfile != NULL) {
		fprintf(logfile, "%s\n", line);
		fflush(logfile);
	}
}

/* ---- a crash's own record (no ReportCrash here: run 060316's second fault left only "Corpse allowed" in the kernel
   log). Into the log file: the signal, the fault address, pc / lr as image + offset, and the stack. ---------------- */

static void
crash_frame(int fd, const char *what, uintptr_t a)
{
	Dl_info d;
	char line[400];

	if (a != 0 && dladdr((void *)a, &d) != 0 && d.dli_fname != NULL) {
		const char *image = strrchr(d.dli_fname, '/');

		snprintf(line, sizeof(line), "  %s %#lx = %s+%#lx (%s)\n", what, (unsigned long)a, image ? image + 1 : d.dli_fname,
		    (unsigned long)(a - (uintptr_t)d.dli_fbase), d.dli_sname ? d.dli_sname : "?");
	} else {
		snprintf(line, sizeof(line), "  %s %#lx\n", what, (unsigned long)a);
	}
	write(fd, line, strlen(line));
}

static void
crash_signal(int sig, siginfo_t *info, void *context)
{
	ucontext_t *uc = context;
	int fd = logfile != NULL ? fileno(logfile) : 2;
	char line[200];
	void *frames[24];
	int n;

	snprintf(line, sizeof(line), "CRASH: signal %d (%s), fault address %p, thread %s\n", sig, strsignal(sig),
	    info ? info->si_addr : NULL, pthread_main_np() ? "main" : "not main");
	write(fd, line, strlen(line));
	if (uc != NULL && uc->uc_mcontext != NULL) {
#ifdef __darwin_arm_thread_state64_get_pc
		crash_frame(fd, "pc", (uintptr_t)__darwin_arm_thread_state64_get_pc(uc->uc_mcontext->__ss));
		crash_frame(fd, "lr", (uintptr_t)__darwin_arm_thread_state64_get_lr(uc->uc_mcontext->__ss));
#else
		crash_frame(fd, "pc", (uintptr_t)uc->uc_mcontext->__ss.__pc);
		crash_frame(fd, "lr", (uintptr_t)uc->uc_mcontext->__ss.__lr);
#endif
	}
	n = backtrace(frames, 24);
	for (int i = 0; i < n; i++) {
		crash_frame(fd, "frame", (uintptr_t)frames[i]);
	}
	signal(sig, SIG_DFL);
	raise(sig);
}

static void
crash_exception(NSException *e)
{
	say("CRASH: an Objective-C exception, %s: %s", e.name.UTF8String, e.reason.UTF8String);
	for (NSString *s in [e.callStackSymbols subarrayWithRange:NSMakeRange(0, MIN(e.callStackSymbols.count, 16u))]) {
		say("  %s", s.UTF8String);
	}
}

static void
crash_record_on(void)
{
	static const int sigs[] = { SIGSEGV, SIGBUS, SIGILL, SIGABRT, SIGTRAP, SIGFPE };
	struct sigaction sa;

	memset(&sa, 0, sizeof(sa));
	sa.sa_sigaction = crash_signal;
	sa.sa_flags = SA_SIGINFO | SA_RESETHAND;
	for (size_t i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) {
		sigaction(sigs[i], &sa, NULL);
	}
	NSSetUncaughtExceptionHandler(crash_exception);
}

/* on unless the line has corenfc=0 (the owner, 2026-12-05, after a bank card and a FeliCa card read through Core NFC:
   "CoreNFC 可以默认打开了"). kern.bootargs is the line as given, without the kernel's k40_defaults: a userland
   program keeps its own default, as inject / eagl / alioth_metal do. */
static BOOL
boot_arg_on(void)
{
	char args[2048];
	size_t n = sizeof(args) - 1;

	if (sysctlbyname("kern.bootargs", args, &n, NULL, 0) != 0) {
		return YES;
	}
	args[n] = 0;
	for (char *t = strtok(args, " "); t != NULL; t = strtok(NULL, " ")) {
		if (strcmp(t, "corenfc=0") == 0) {
			return NO;
		}
	}
	return YES;
}

/* whether a reply block takes what this file passes: "v" then the block, then the arguments' types in order */
static BOOL
block_takes(id block, const char *what, const char *const *types, int count)
{
	const char *sig;
	NSMethodSignature *m;

	/* (run 054825, 12-05: endSession:'s argument had no block signature, was called all the same, and the process jumped
	   into data -- "Data/Stack execution not permitted". Only a block with a signature is ever called.) */
	if (block == nil || ![block isKindOfClass:NSClassFromString(@"NSBlock")]) {
		say("%s: the reply is not a block (%s): NOT called", what, block ? object_getClassName(block) : "nil");
		return NO;
	}
	sig = _Block_signature((__bridge void *)block);
	if (sig == NULL) {
		say("%s: the reply block has no signature: NOT called", what);
		return NO;
	}
	/* (each reply's signature once in the log: what CoreNFC's interface made of it) */
	@synchronized (NSNull.null) {
		static NSMutableSet *seen;

		if (seen == nil) {
			seen = [NSMutableSet set];
		}
		if (![seen containsObject:@(what)]) {
			[seen addObject:@(what)];
			say("%s: the reply block is %s (%s)", what, sig, object_getClassName(block));
		}
	}
	@try {
		m = [NSMethodSignature signatureWithObjCTypes:sig];
	} @catch (NSException *e) {
		say("%s: the reply block's signature %s does not parse (%s): NOT called", what, sig, e.reason.UTF8String);
		return NO;
	}
	if ((int)m.numberOfArguments != count + 1) {
		say("%s: the reply block is %s -- %d arguments, %d expected: NOT called", what, sig,
		    (int)m.numberOfArguments - 1, count);
		return NO;
	}
	for (int i = 0; i < count; i++) {
		const char *t = [m getArgumentTypeAtIndex:(NSUInteger)i + 1];

		if (t[0] != types[i][0]) {
			say("%s: the reply block is %s -- argument %d is %s, %s expected: NOT called", what, sig, i, t, types[i]);
			return NO;
		}
	}
	return YES;
}

/* a reply kept past the method's return (dispatch_async): copied first. NSXPC hands endSession: an __NSStackBlock__
   (run 061819's log), and ARC only retains an `id` it captures -- a stack block called later runs a dead frame (runs
   054825 and 060316: the process died, the first time with "Data/Stack execution not permitted"). */
static id
reply_kept(id block)
{
	return [block isKindOfClass:NSClassFromString(@"NSBlock")] ? [block copy] : block;
}

static NSError *
nfc_error(NSInteger code, NSString *text)
{
	return [NSError errorWithDomain:@"NFCError" code:code userInfo:@{ NSLocalizedDescriptionKey: text }];
}

static void
reply_error(id block, const char *what, NSError *error)
{
	static const char *const types[] = { "@" };

	if (block != nil && block_takes(block, what, types, 1)) {
		((void (^)(NSError *))block)(error);
	}
}

/* ---- the device ---------------------------------------------------------------------------------------------- */

static dispatch_queue_t nfc_queue;      /* every ioctl, in order */
static int nfc_fd = -1;

static BOOL
device_open(void)
{
	if (nfc_fd < 0) {
		nfc_fd = open("/dev/hakios-nfc", O_RDWR);
		if (nfc_fd < 0) {
			say("/dev/hakios-nfc: %s", strerror(errno));
			return NO;
		}
	}
	return YES;
}

static void
device_close(void)
{
	if (nfc_fd >= 0) {
		ioctl(nfc_fd, HAKIOS_NFC_RELEASE);
		close(nfc_fd);
		nfc_fd = -1;
	}
}

/* one exchange; the answer, or nil */
static NSData *
exchange(const void *bytes, size_t length, uint32_t *status)
{
	static struct hakios_nfc_xfer x;

	if (nfc_fd < 0 || length == 0 || length > sizeof(x.command)) {
		return nil;
	}
	memset(&x, 0, sizeof(x));
	x.timeout_ms = 3000;
	x.command_length = (uint32_t)length;
	memcpy(x.command, bytes, length);
	if (ioctl(nfc_fd, HAKIOS_NFC_XFER, &x) != 0) {
		say("an exchange of %zu bytes: %s (status %#x)", length, strerror(errno), x.status);
		if (status != NULL) {
			*status = x.status;
		}
		return nil;
	}
	return [NSData dataWithBytes:x.answer length:x.answer_length];
}

/* ---- a reader session ---------------------------------------------------------------------------------------- */

@interface CNSession : NSObject
@property (strong, nonatomic) id<CNClientCallbacks> callbacks;   /* the client's NFReaderSessionCallbacks (a proxy) */
@property (strong, nonatomic) NSArray<NSData *> *aids;  /* its ISO 7816 select-identifiers, in its order */
@property (strong, nonatomic) id tag;                   /* the activated card, as an NFTagInternal */
@property (nonatomic) uint32_t tech;
@property (atomic) BOOL polling, ended;
@end

static NSData *
hex_data(NSString *hex)
{
	NSMutableData *d = [NSMutableData data];

	for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
		unsigned v;

		if (sscanf([hex substringWithRange:NSMakeRange(i, 2)].UTF8String, "%2x", &v) != 1) {
			return nil;
		}
		uint8_t b = (uint8_t)v;
		[d appendBytes:&b length:1];
	}
	return d;
}

/* the ATS's historical bytes: after T0 and the interface bytes T0 says are there (the driver gives the ATS from T0) */
static NSData *
historical_bytes(const struct hakios_nfc_card *c)
{
	if (c->params_length < 1) {
		return [NSData data];
	}
	uint8_t t0 = c->params[0];
	unsigned at = 1 + ((t0 & 0x10) != 0) + ((t0 & 0x20) != 0) + ((t0 & 0x40) != 0);

	return at < c->params_length ? [NSData dataWithBytes:c->params + at length:c->params_length - at] : [NSData data];
}

@implementation CNSession

/* the card the kernel activated as Apple's tag object (libnfshared's NFTagInternal: its ivars set by KVC) */
- (id)makeTag:(const struct hakios_nfc_card *)c
{
	Class T = NSClassFromString(@"NFTagInternal");
	id tag = [[T alloc] init];
	NSData *uid = [NSData dataWithBytes:c->id length:c->id_length <= 10 ? c->id_length : 10];

	@try {
		if (c->tech == HAKIOS_NFC_FELICA) {
			uint8_t frame[9] = { 0x0c };
			NSData *codes;
			NSData *system = nil;

			memcpy(frame + 1, c->id, 8);
			codes = exchange(frame, sizeof(frame), NULL);   /* Request System Code: 0D IDm n codes... */
			if (codes.length >= 12 && ((const uint8_t *)codes.bytes)[0] == 0x0d) {
				system = [codes subdataWithRange:NSMakeRange(10, 2)];
			}
			[tag setValue:@7 forKey:@"type"];
			[tag setValue:@4 forKey:@"technology"];
			[tag setValue:uid forKey:@"identifier"];
			[tag setValue:uid forKey:@"idm"];
			[tag setValue:[NSData dataWithBytes:c->pmm length:8] forKey:@"pmm"];
			if (system != nil) {
				[tag setValue:system forKey:@"appData"];
				[tag setValue:@[ system ] forKey:@"allSystemCodes"];
			}
			say("a FeliCa card: system code %s", system ? "read" : "not read");
		} else {
			BOOL b = c->tech == HAKIOS_NFC_ISO_DEP_B;
			NSData *selected = nil;

			[tag setValue:@(b ? 6 : 3) forKey:@"type"];
			[tag setValue:@(b ? 2 : 1) forKey:@"technology"];
			[tag setValue:uid forKey:@"identifier"];
			[tag setValue:uid forKey:@"uid"];
			if (!b) {
				/* (the driver keeps SENS_RES with its first byte low: atqa in the order it came over the air) */
				uint8_t atqa[2] = { (uint8_t)c->sens_res, (uint8_t)(c->sens_res >> 8) }, sak = c->sel_res;

				[tag setValue:[NSData dataWithBytes:atqa length:2] forKey:@"atqa"];
				[tag setValue:[NSData dataWithBytes:&sak length:1] forKey:@"sak"];
				[tag setValue:historical_bytes(c) forKey:@"historicalBytes"];
			}
			/* as nfcd: the card is an ISO 7816 tag with the first of the app's identifiers that it selects */
			for (NSData *aid in self.aids) {
				uint8_t apdu[5 + 16 + 1] = { 0x00, 0xa4, 0x04, 0x00, (uint8_t)aid.length };
				NSData *answer;

				if (aid.length == 0 || aid.length > 16) {
					continue;
				}
				memcpy(apdu + 5, aid.bytes, aid.length);
				apdu[5 + aid.length] = 0x00;
				answer = exchange(apdu, 6 + aid.length, NULL);
				if (answer.length >= 2) {
					const uint8_t *a = answer.bytes;

					if (a[answer.length - 2] == 0x90 && a[answer.length - 1] == 0x00) {
						selected = aid;
						break;
					}
				}
			}
			if (selected != nil) {
				[tag setValue:selected forKey:@"appData"];
			}
			say("an ISO-DEP card (NFC-%c): %lu of the app's %lu identifiers tried, %s", b ? 'B' : 'A',
			    (unsigned long)(selected ? [self.aids indexOfObject:selected] + 1 : self.aids.count),
			    (unsigned long)self.aids.count, selected ? "one selected" : "none selected");
		}
	} @catch (NSException *e) {
		say("NFTagInternal: %s", e.reason.UTF8String);
	}
	return tag;
}

- (void)pollWithTechs:(uint32_t)techs
{
	dispatch_async(nfc_queue, ^{
		if (!device_open()) {
			return;
		}
		while (self.polling && !self.ended) {
			struct hakios_nfc_wait w;

			memset(&w, 0, sizeof(w));
			w.timeout_ms = 1000;
			w.techs = techs;
			if (ioctl(nfc_fd, HAKIOS_NFC_WAIT, &w) != 0) {
				if (errno != ETIMEDOUT) {
					say("waiting for a card: %s", strerror(errno));
					usleep(500 * 1000);
				}
				continue;
			}
			self.polling = NO;
			self.tech = w.card.tech;
			self.tag = [self makeTag:&w.card];
			if (self.ended) {
				say("a card, but the session has ended: not told");
				break;
			}
			say("a card: telling the client (didDetectTags:)");
			[self.callbacks didDetectTags:@[ self.tag ] connectedTagIndex:0];
		}
	});
}

/* NFReaderSessionInterface */

- (void)startPollingForTags:(unsigned long long)method sessionConfig:(unsigned long long)config
    completion:(void (^)(NSError *))completion
{
	uint32_t techs = 0;

	if (method & 0x8) {
		techs |= HAKIOS_NFC_ISO_DEP_A | HAKIOS_NFC_ISO_DEP_B;     /* ISO 14443 */
	}
	if (method & 0x10) {
		techs |= HAKIOS_NFC_FELICA;                             /* ISO 18092 */
	}
	say("startPollingForTags: method %#llx config %#llx -> techs %#x", method, config, techs);
	if (techs == 0) {
		reply_error(completion, "startPollingForTags", nfc_error(1, @"only ISO 14443 and FeliCa cards are read here"));
		return;
	}
	self.polling = YES;
	reply_error(completion, "startPollingForTags", nil);
	[self pollWithTechs:techs];
}

- (void)startPollingForNDEFMessagesWithSessionConfig:(unsigned long long)config completion:(id)completion
{
	say("startPollingForNDEFMessages: not served yet");
	reply_error(completion, "startPollingForNDEF", nfc_error(1, @"NDEF reader sessions are not served yet"));
}

- (void)stopPollingWithCompletion:(id)completion
{
	completion = reply_kept(completion);
	self.polling = NO;
	dispatch_async(nfc_queue, ^{
		if (nfc_fd >= 0) {
			ioctl(nfc_fd, HAKIOS_NFC_RELEASE);
		}
		reply_error(completion, "stopPolling", nil);
	});
}

- (void)restartPollingWithCompletion:(id)completion
{
	completion = reply_kept(completion);
	self.polling = YES;
	dispatch_async(nfc_queue, ^{
		if (nfc_fd >= 0) {
			ioctl(nfc_fd, HAKIOS_NFC_RELEASE);
		}
		reply_error(completion, "restartPolling", nil);
	});
	[self pollWithTechs:self.tech ? (self.tech == HAKIOS_NFC_FELICA ? HAKIOS_NFC_FELICA :
	    HAKIOS_NFC_ISO_DEP_A | HAKIOS_NFC_ISO_DEP_B) : 7];
}

- (void)connect:(id)tag completion:(id)completion
{
	say("connect: the card is connected already");
	reply_error(completion, "connect", self.tag != nil ? nil : nfc_error(2, @"no card"));
}

- (void)disconnectWithCardRemoval:(BOOL)removal completion:(id)completion
{
	completion = reply_kept(completion);
	dispatch_async(nfc_queue, ^{
		if (nfc_fd >= 0) {
			ioctl(nfc_fd, HAKIOS_NFC_RELEASE);
		}
		self.tag = nil;
		reply_error(completion, "disconnect", nil);
	});
}

- (void)transceive:(NSData *)data completion:(id)completion
{
	static const char *const types[] = { "@", "@", "@" };

	completion = reply_kept(completion);
	dispatch_async(nfc_queue, ^{
		BOOL felica = self.tech == HAKIOS_NFC_FELICA;
		NSData *command = data, *answer;
		NSError *error = nil;
		uint32_t status = 0;

		/* (CoreNFC puts the FeliCa frame's length byte first; the driver adds its own) */
		if (felica && data.length > 1) {
			command = [data subdataWithRange:NSMakeRange(1, data.length - 1)];
		}
		answer = exchange(command.bytes, command.length, &status);
		if (answer == nil) {
			error = nfc_error(100, @"the card did not answer");
		} else if (felica) {
			NSMutableData *framed = [NSMutableData dataWithCapacity:answer.length + 1];
			uint8_t n = (uint8_t)(answer.length + 1);

			[framed appendBytes:&n length:1];
			[framed appendData:answer];
			answer = framed;
		}
		say("transceive: %lu bytes out, %lu back%s", (unsigned long)data.length, (unsigned long)answer.length,
		    error ? " (an error)" : "");
		if (block_takes(completion, "transceive", types, 3)) {
			((void (^)(id, NSData *, NSError *))completion)(self.tag, answer, error);
		}
	});
}

- (void)checkPresenceWithCompletion:(id)completion
{
	static const char *const types[] = { "@", "B" };

	if (block_takes(completion, "checkPresence", types, 2)) {
		((void (^)(NSError *, BOOL))completion)(nil, self.tag != nil);
	}
}

- (void)updateSharingUIScanText:(NSString *)text completion:(id)completion
{
	reply_error(completion, "updateSharingUIScanText", nil);
}

- (void)updateSharingUIStateOnInvalidation:(long long)state completion:(id)completion
{
	reply_error(completion, "updateSharingUIStateOnInvalidation", nil);
}

- (void)ndefReadWithCompletion:(id)completion
{
	static const char *const types[] = { "@", "@" };

	if (block_takes(completion, "ndefRead", types, 2)) {
		((void (^)(NSError *, id))completion)(nfc_error(1, @"NDEF is not served yet"), nil);
	}
}

- (void)ndefWrite:(id)message completion:(id)completion
{
	reply_error(completion, "ndefWrite", nfc_error(1, @"writing is not served (read only)"));
}

- (void)checkNdefSupportWithCompletion:(id)completion
{
	static const char *const types[] = { "q", "Q", "@" };

	if (block_takes(completion, "checkNdefSupport", types, 3)) {
		((void (^)(long long, unsigned long long, NSError *))completion)(1, 0, nil);       /* (1: not supported) */
	}
}

- (void)writeProtectNDEFTagWithCompletion:(id)completion
{
	reply_error(completion, "writeProtect", nfc_error(1, @"writing is not served (read only)"));
}

- (void)setECPPayload:(id)payload completion:(id)completion
{
	reply_error(completion, "setECPPayload", nfc_error(1, @"not served"));
}

- (void)performVAS:(id)request completion:(id)completion
{
	say("performVAS: not served");
}

/* NFSessionInterface */

- (void)endSession:(id)completion
{
	static const char *const none[] = { NULL };

	say("endSession");
	self.polling = NO;
	self.ended = YES;
	/* (the reply at once: it is an __NSStackBlock__ -- called later from nfc_queue, as runs 054825 and 060316 did, it
	   ran a dead stack frame and the process died; see reply_kept) */
	if (completion != nil && block_takes(completion, "endSession", none, 0)) {
		@try {
			((void (^)(void))completion)();
		} @catch (NSException *e) {
			say("endSession: the reply raised %s", e.reason.UTF8String);
		}
		say("endSession: replied");
	}
	/* (as nfcd when its sheet goes away: CoreNFC's -[NFCReaderSession didUIControllerInvalidate:] is what calls the
	   app's readerSession:didInvalidateWithError: -- invalidateSession itself passes activateCallback:NO. In a session
	   that is already ending it takes the code it stored (200, user canceled, for invalidateSession); otherwise our
	   error's code 48 maps to 200. Run 104252: without this the app never heard its session end.) */
	[self.callbacks didUIControllerInvalidate:[NSError errorWithDomain:@"com.apple.nfcd" code:48 userInfo:nil]];
	say("endSession: the client told its session is over (didUIControllerInvalidate:)");
	dispatch_async(nfc_queue, ^{
		device_close();
		self.tag = nil;
	});
}

- (void)prioritizeSessionWithCompletion:(id)completion
{
	reply_error(completion, "prioritizeSession", nil);
}

- (void)createHandoffTokenWithCompletion:(id)completion
{
	say("createHandoffToken: not served");
}

- (void)activateWithToken:(id)token completion:(id)completion
{
	reply_error(completion, "activateWithToken", nil);
}

@end

/* ---- the hardware manager ------------------------------------------------------------------------------------ */

@interface CNManager : NSObject
@end

/* the client's ISO 7816 identifiers, from its Info.plist (an app's bundle, or a tool's embedded __info_plist) */
static NSArray<NSData *> *
client_aids(pid_t pid)
{
	char path[1024];
	NSDictionary *info = nil;
	NSMutableArray *aids = [NSMutableArray array];

	if (proc_pidpath(pid, path, sizeof(path)) <= 0) {
		return aids;
	}
	NSString *exe = [NSString stringWithUTF8String:path];
	NSRange app = [exe rangeOfString:@".app/"];

	if (app.location != NSNotFound) {
		info = [NSBundle bundleWithPath:[exe substringToIndex:app.location + 4]].infoDictionary;
	} else {
		info = CFBridgingRelease(CFBundleCopyInfoDictionaryForURL((__bridge CFURLRef)[NSURL fileURLWithPath:exe]));
	}
	for (NSString *hex in info[@"com.apple.developer.nfc.readersession.iso7816.select-identifiers"]) {
		NSData *d = [hex isKindOfClass:NSString.class] ? hex_data(hex) : nil;

		if (d.length > 0) {
			[aids addObject:d];
		}
	}
	say("client %d (%s): %lu ISO 7816 identifiers", pid, exe.lastPathComponent.UTF8String, (unsigned long)aids.count);
	return aids;
}

@implementation CNManager

- (void)areFeaturesSupported:(unsigned long long)features completion:(id)completion
{
	static const char *const types[] = { "B", "@" };
	BOOL yes = (features & (0x8 | 0x20)) == 0;      /* (not ISO 15693 sessions, not VAS) */

	say("areFeaturesSupported: %#llx -> %s", features, yes ? "yes" : "no");
	if (block_takes(completion, "areFeaturesSupported", types, 2)) {
		((void (^)(BOOL, NSError *))completion)(yes, nil);
	}
}

- (void)queueReaderSession:(id)callbacks sessionConfig:(id)config completion:(id)completion
{
	static const char *const types[] = { "@", "B", "@" };
	NSXPCConnection *connection = [NSXPCConnection currentConnection];
	CNSession *session = [CNSession new];

	session.callbacks = (id<CNClientCallbacks>)callbacks;
	session.aids = client_aids(connection.processIdentifier);
	say("queueReaderSession: %s", [[config description] UTF8String]);
	if (!block_takes(completion, "queueReaderSession", types, 3)) {
		return;
	}
	((void (^)(id, BOOL, NSError *))completion)(session, YES, nil);
	[session.callbacks didStartSession:nil];
	__weak CNSession *weak = session;
	connection.invalidationHandler = ^{
		CNSession *s = weak;

		say("the client's connection is gone");
		s.polling = NO;
		s.ended = YES;
		dispatch_async(nfc_queue, ^{
			device_close();
		});
	};
	objc_setAssociatedObject(connection, "session", session, OBJC_ASSOCIATION_RETAIN);
}

@end

/* ---- the listener -------------------------------------------------------------------------------------------- */

@interface CNListener : NSObject <NSXPCListenerDelegate>
@property (strong, nonatomic) NSXPCInterface *exported, *remote;
@property (strong, nonatomic) CNManager *manager;
@end

@implementation CNListener

- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection
{
	say("a client: pid %d", connection.processIdentifier);
	connection.exportedInterface = self.exported;
	connection.exportedObject = self.manager;
	connection.remoteObjectInterface = self.remote;
	[connection resume];
	return YES;
}

@end

int
main(void)
{
	@autoreleasepool {
		logfile = fopen("/private/var/tmp/corenfc.log", "a");
		if (!boot_arg_on()) {
			say("corenfc=0 is on the boot line: not serving (Core NFC: reading not available)");
			return 0;
		}
		crash_record_on();
		if (dlopen("/System/Library/Frameworks/CoreNFC.framework/CoreNFC", RTLD_NOW) == NULL ||
		    dlopen("/usr/lib/libnfshared.dylib", RTLD_NOW) == NULL) {
			say("CoreNFC / libnfshared: %s", dlerror());
			return 1;
		}
		Class managerInterface = NSClassFromString(@"NFCHardwareManagerInterface");
		Class callbacksInterface = NSClassFromString(@"NFCHardwareManagerCallbacks");

		if (managerInterface == nil || callbacksInterface == nil || NSClassFromString(@"NFTagInternal") == nil) {
			say("CoreNFC's interface classes are not there");
			return 1;
		}
		nfc_queue = dispatch_queue_create("corenfc.device", DISPATCH_QUEUE_SERIAL);
		CNListener *delegate = [CNListener new];

		delegate.exported = [managerInterface interface];
		delegate.remote = [callbacksInterface interface];
		delegate.manager = [CNManager new];
		/* (the SDK marks initWithMachServiceName: unavailable on iOS; it is there, and iOS's own daemons use it) */
		NSXPCListener *listener = ((NSXPCListener * (*)(id, SEL, NSString *))objc_msgSend)([NSXPCListener alloc],
		    sel_registerName("initWithMachServiceName:"), @"com.apple.nfcd.service.corenfc");

		listener.delegate = delegate;
		[listener resume];
		say("serving com.apple.nfcd.service.corenfc over /dev/hakios-nfc");
		[[NSRunLoop currentRunLoop] run];
	}
	return 0;
}
