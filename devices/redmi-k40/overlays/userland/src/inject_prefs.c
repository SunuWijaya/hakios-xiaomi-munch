/*
 * libhakios.prefs.dylib: allow Settings to show the stock CELLULAR row
 * (PSCapabilityManager "cellular-data" override) and guard PSUICellularController
 * against an empty specifier list while telephony/SIM finishes initializing.
 */
#include <CoreFoundation/CoreFoundation.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static IMP original_viewDidLoad;
static IMP original_viewWillAppear;
static IMP original_viewDidAppear;
static IMP original_reloadSpecifiers;
static IMP original_cell_page_specifiers;
static int console_fd = -1;
static int cell_page_hooked;

static void
say(const char *format, ...)
{
	char buffer[512];
	va_list arguments;
	int length;

	va_start(arguments, format);
	length = vsnprintf(buffer, sizeof(buffer), format, arguments);
	va_end(arguments);
	if (length <= 0) {
		return;
	}
	if ((size_t)length > sizeof(buffer) - 1) {
		length = (int)(sizeof(buffer) - 1);
	}
	if (console_fd < 0) {
		console_fd = open("/dev/console", O_WRONLY | O_NOCTTY);
	}
	if (console_fd >= 0) {
		(void)write(console_fd, buffer, (size_t)length);
	}
	(void)write(2, buffer, (size_t)length);
}

static const char *
class_name_of(id object)
{
	const char *name;

	if (object == NULL) {
		return "?";
	}
	name = object_getClassName(object);
	return name != NULL ? name : "?";
}

static void
ensure_capability_override(void)
{
	static int said;
	Class manager = objc_getClass("PSCapabilityManager");
	Class dict_class = objc_getClass("NSMutableDictionary");
	id shared, overrides;

	if (manager == NULL || dict_class == NULL) {
		return;
	}
	shared = ((id (*)(id, SEL))objc_msgSend)(manager, sel_registerName("sharedManager"));
	if (shared == NULL || !((BOOL (*)(id, SEL, SEL))objc_msgSend)(shared,
	    sel_registerName("respondsToSelector:"), sel_registerName("setOverrides:"))) {
		return;
	}
	overrides = ((id (*)(id, SEL))objc_msgSend)(shared, sel_registerName("overrides"));
	if (overrides == NULL) {
		overrides = ((id (*)(id, SEL))objc_msgSend)(dict_class, sel_registerName("dictionary"));
		if (overrides != NULL) {
			((void (*)(id, SEL, id))objc_msgSend)(shared, sel_registerName("setOverrides:"), overrides);
		}
	}
	if (overrides == NULL) {
		return;
	}
	((void (*)(id, SEL, id, id))objc_msgSend)(overrides,
	    sel_registerName("setObject:forKeyedSubscript:"), (id)kCFBooleanTrue, (id)CFSTR("cellular-data"));
	if (!said) {
		said = 1;
		say("hakios-prefs: cellular-data answered true: stock CELLULAR row enabled\n");
	}
}

static id
cell_page_specifiers(id self, SEL _cmd)
{
	static int logged;
	id list = original_cell_page_specifiers != NULL ?
	    ((id (*)(id, SEL))original_cell_page_specifiers)(self, _cmd) : NULL;
	unsigned long count = list != NULL ?
	    ((unsigned long (*)(id, SEL))objc_msgSend)(list, sel_registerName("count")) : 0;

	if (count > 0) {
		if (logged < 4) {
			logged++;
			say("hakios-prefs: PSUICellularController -specifiers returned %lu native items\n", count);
		}
		return list;
	}
	if (((BOOL (*)(id, SEL, SEL))objc_msgSend)(self,
	    sel_registerName("respondsToSelector:"), sel_registerName("_deadTelephonySpecifiers"))) {
		id dead = ((id (*)(id, SEL))objc_msgSend)(self,
		    sel_registerName("_deadTelephonySpecifiers"));
		unsigned long dead_count = dead != NULL ?
		    ((unsigned long (*)(id, SEL))objc_msgSend)(dead, sel_registerName("count")) : 0;

		if (dead_count > 0) {
			if (((BOOL (*)(id, SEL, SEL))objc_msgSend)(self,
			    sel_registerName("respondsToSelector:"), sel_registerName("setSpecifiers:"))) {
				((void (*)(id, SEL, id))objc_msgSend)(self,
				    sel_registerName("setSpecifiers:"), dead);
			} else {
				Ivar ivar = class_getInstanceVariable(object_getClass(self), "_specifiers");
				if (ivar != NULL) {
					object_setIvar(self, ivar, dead);
				}
			}
			return dead;
		}
	}
	return list;
}

static void
hook_cell_page(id self)
{
	Method method;
	Class cls;

	if (cell_page_hooked || strcmp(class_name_of(self), "PSUICellularController") != 0) {
		return;
	}
	cell_page_hooked = 1;
	cls = object_getClass(self);
	method = cls != NULL ? class_getInstanceMethod(cls, sel_registerName("specifiers")) : NULL;
	if (method == NULL) {
		return;
	}
	original_cell_page_specifiers = method_getImplementation(method);
	method_setImplementation(method, (IMP)cell_page_specifiers);
	say("hakios-prefs: hooked PSUICellularController -specifiers\n");
}

/*
 * (2026-12-05) Settings > Accessibility > Touch shows its Tap to Wake row only if AXHasCapability("TapToWake"), i.e.
 * -[AXCapabilityManager isCapabilityAvailable:], says yes; the capability comes from Apple's multitouch controller,
 * which this port has not, so the row was missing. The port follows the switch (libhakios.dylib, inject.c: backboardd's
 * TouchDetectionMode; the kernel's touch_wake=3), and it starts off (inject_sb.c): "TapToWake" is answered yes here.
 * AccessibilityUtilities comes with the Accessibility pane: hooked lazily, as the capability override above.
 */
static IMP original_isCapabilityAvailable;

static BOOL
ax_isCapabilityAvailable(id self, SEL _cmd, id capability)
{
	if (capability != nil && CFGetTypeID((CFTypeRef)capability) == CFStringGetTypeID() &&
	    CFEqual((CFStringRef)capability, CFSTR("TapToWake"))) {
		return YES;
	}
	return original_isCapabilityAvailable != NULL ?
	    ((BOOL (*)(id, SEL, id))original_isCapabilityAvailable)(self, _cmd, capability) : NO;
}

static void
ensure_tap_to_wake_capability(void)
{
	Class cls;
	Method method;

	if (original_isCapabilityAvailable != NULL || (cls = objc_getClass("AXCapabilityManager")) == NULL) {
		return;
	}
	method = class_getInstanceMethod(cls, sel_registerName("isCapabilityAvailable:"));
	if (method != NULL) {
		original_isCapabilityAvailable = method_setImplementation(method, (IMP)ax_isCapabilityAvailable);
		say("hakios-prefs: AXCapabilityManager says TapToWake is available (Settings > Accessibility > Touch > Tap to "
		    "Wake shown)\n");
	}
}

static void
prefs_viewDidLoad(id self, SEL _cmd)
{
	ensure_capability_override();
	ensure_tap_to_wake_capability();
	hook_cell_page(self);
	if (original_viewDidLoad != NULL) {
		((void (*)(id, SEL))original_viewDidLoad)(self, _cmd);
	}
}

static void
prefs_viewWillAppear(id self, SEL _cmd, BOOL animated)
{
	ensure_capability_override();
	ensure_tap_to_wake_capability();
	hook_cell_page(self);
	if (original_viewWillAppear != NULL) {
		((void (*)(id, SEL, BOOL))original_viewWillAppear)(self, _cmd, animated);
	}
}

static void
prefs_viewDidAppear(id self, SEL _cmd, BOOL animated)
{
	ensure_capability_override();
	ensure_tap_to_wake_capability();
	if (original_viewDidAppear != NULL) {
		((void (*)(id, SEL, BOOL))original_viewDidAppear)(self, _cmd, animated);
	}
}

static void
prefs_reloadSpecifiers(id self, SEL _cmd)
{
	ensure_capability_override();
	ensure_tap_to_wake_capability();
	if (original_reloadSpecifiers != NULL) {
		((void (*)(id, SEL))original_reloadSpecifiers)(self, _cmd);
	}
}

__attribute__((constructor)) static void
prefs_init(void)
{
	Class cls = objc_getClass("PSListController");
	Method method;

	ensure_capability_override();
	ensure_tap_to_wake_capability();
	if (cls == NULL) {
		return;
	}
	method = class_getInstanceMethod(cls, sel_registerName("viewDidLoad"));
	if (method != NULL) {
		original_viewDidLoad = method_setImplementation(method, (IMP)prefs_viewDidLoad);
	}
	method = class_getInstanceMethod(cls, sel_registerName("viewWillAppear:"));
	if (method != NULL) {
		original_viewWillAppear = method_setImplementation(method, (IMP)prefs_viewWillAppear);
	}
	method = class_getInstanceMethod(cls, sel_registerName("viewDidAppear:"));
	if (method != NULL) {
		original_viewDidAppear = method_setImplementation(method, (IMP)prefs_viewDidAppear);
	}
	method = class_getInstanceMethod(cls, sel_registerName("reloadSpecifiers"));
	if (method != NULL) {
		original_reloadSpecifiers = method_setImplementation(method, (IMP)prefs_reloadSpecifiers);
	}
	say("hakios-prefs: hooked PSListController\n");
}
