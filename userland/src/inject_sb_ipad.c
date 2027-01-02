/*
 * libhakios.ipad.dylib: opt-in iPadOS 16.5 multitasking UI for SpringBoard.
 *
 * Loaded via dlopen() from libhakios.sb.dylib (userland/src/inject_sb.c) only
 * when at least one ipad_* boot-arg is enabled:
 *
 *   ipad_ui=1          Enable Status Bar, Floating Dock, Medusa (Split View &
 *                      Slide Over), Home Screen rotation, and iPhone-only guard.
 *   ipad_status=0|1|2|3
 *                      Override iPad status bar provider:
 *                        0 = off (keep stock / Split provider)
 *                        1 = Pad (RoundedPad on rounded displays)
 *                        2 = Pad/Cellular (RoundedPad_ForcedCellular on rounded)
 *                        3 = Pad/NoCell (RoundedPad_ForcedNoCell on rounded)
 *   ipad_status_pad=N  Extra top padding for the iPad status bar, in points
 *                      (default 12 when status bar is enabled, 0..40).
 *   ipad_dock=0|1      Override Floating Dock (SBFloatingDockController).
 *   ipad_medusa=0|1    Override Medusa Split View & Slide Over (value 2).
 *   ipad_rotate=0|1    Override Home Screen UIKit rotation (style 2).
 *   ipad_dock_inset_p=N
 *                      Override portrait bottom layout inset (points, optional).
 *   ipad_dock_inset_l=N
 *                      Override landscape bottom layout inset (points, optional).
 *   ipad_debug=1       Log hooked selectors, policy decisions, and app classes.
 *
 * Optional user preferences plist:
 *   /var/mobile/Library/Preferences/com.hakios.ipadui.plist
 *     ForceFullScreen (array of bundle IDs)
 *     AllowSplitView  (array of bundle IDs)
 *     AllowSlideOver  (array of bundle IDs)
 *     DockBottomInsetPortrait  (number)
 *     DockBottomInsetLandscape (number)
 *     StatusBarTopPadding      (number, 0..40)
 *
 * Design rules:
 *   - Never modifies global MobileGestalt / DeviceClass / ProductType, so
 *     Settings continues to identify the device as iPhone X and hardware/audio
 *     paths remain untouched.
 *   - Runs strictly inside SpringBoard; non-SpringBoard processes are clean.
 *   - Every method replacement validates the exact unslid 20F66 (iPhone10,3)
 *     address before patching. On mismatch it logs and leaves the method alone.
 */
#include <CoreFoundation/CoreFoundation.h>
#include <mach-o/dyld.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

#include "gnss_bootargs.h"

extern const void *_dyld_get_shared_cache_range(size_t *length);

#define CACHE_BASE 0x180000000UL
#define IPAD_PREFS_PATH "/var/mobile/Library/Preferences/com.hakios.ipadui.plist"

/* Verified unslid method addresses from 20F66__iPhone10,3_6 dyld shared cache. */
#define ADDR_SBPLATFORM_MEDUSA_CAP      0x1c4a11efcUL
#define ADDR_SBPLATFORM_ROUND_PAD       0x1c4be4a48UL
#define ADDR_FLOATING_DOCK_SUPPORTED    0x1c4a0b7e4UL
#define ADDR_ICON_CTRL_DOCK_SUPPORTED   0x1c4bfbb00UL
#define ADDR_SB_HOME_ROT_STYLE          0x1c4a0b640UL
#define ADDR_SB_HOME_ROT_WANTS_UIKIT    0x1c4a0b620UL
#define ADDR_SBSTATUSBAR_IOS_SUBCLASS   0x189ab487cUL
#define ADDR_SBSTATUSBAR_PAD_HEIGHT     0x189aa81c0UL
#define ADDR_SBSTATUSBAR_PAD_BASELINE   0x189aa81f8UL
#define ADDR_SBSTATUSBAR_ROUND_HEIGHT   0x189aab758UL
#define ADDR_SBSTATUSBAR_ROUND_BASELINE 0x189aab768UL
#define ADDR_SBSTATUSBAR_PAD_NORMAL_FONT 0x189aa8250UL
#define ADDR_SBSTATUSBAR_PAD_EXPANDED_FONT 0x189aa82c4UL
#define ADDR_SBSTATUSBAR_PAD_PILL_FONT 0x189aa8338UL
#define ADDR_SBSTATUSBAR_PAD_PILL_SMALL_FONT 0x189aa83acUL
#define ADDR_SBSTATUSBAR_PAD_EXPANDED_PILL_FONT 0x189aa8420UL
#define ADDR_SBSTATUSBAR_ROUND_PILL_FONT 0x189aab78cUL
#define ADDR_SBSTATUSBAR_ROUND_PILL_SMALL_FONT 0x189aab800UL
#define ADDR_UIDEVICE_IDIOM             0x188e7797cUL
#define ADDR_SB_OVERLAY_IDIOM_RET       0x1c4c20fbcUL
#define ADDR_SB_SWITCHER_ROOT_IDIOM_RET 0x1c4e01890UL
#define ADDR_SB_SWITCHER_STYLE_IDIOM_RET 0x1c4e01af0UL
#define ADDR_SB_SWITCHER_EFFECTIVE_STYLE_IDIOM_RET 0x1c4f49e38UL
#define ADDR_SBAPP_SWITCHER_STYLE       0x1c4a759b4UL
#define ADDR_SBMAINWORKSPACE_MEDUSA     0x1c4a11e60UL
#define ADDR_SBAPP_IS_MEDUSA_CAPABLE    0x1c4aa4e30UL
#define ADDR_SBAPP_SUPPORTS_MULTIWIN    0x1c4d39948UL
#define ADDR_SBAPPINFO_WANTS_FULLSCREEN 0x1c4a12010UL
#define ADDR_SBAPPINFO_SUPPORTS_MW      0x1c4b89f18UL
#define ADDR_GRID_PORTRAIT_INSETS       0x1c44d964cUL
#define ADDR_GRID_LANDSCAPE_INSETS      0x1c4631f90UL
#define ADDR_SB_DISPLAY_LAYOUT_CALC     0x1c4cebfdcUL
#define ADDR_SB_COPLANAR_FRAME          0x1c4ec6484UL
#define ADDR_SB_HOME_FLOOR_FRAME        0x1c4c5c624UL
#define ADDR_SB_GRID_FLOOR_FRAME        0x1c4fcd4f0UL

typedef struct {
	double top;
	double left;
	double bottom;
	double right;
} ipad_edge_insets_t;

typedef struct {
	double x;
	double y;
} ipad_cgpoint_t;

typedef struct {
	double width;
	double height;
} ipad_cgsize_t;

typedef struct {
	ipad_cgpoint_t origin;
	ipad_cgsize_t size;
} ipad_cgrect_t;

struct ipad_config {
	unsigned master;
	unsigned status_mode;
	unsigned dock;
	unsigned medusa;
	unsigned rotate;
	unsigned debug;
	double dock_inset_portrait;
	double dock_inset_landscape;
	double status_pad;
};

static uintptr_t cache_slide;
static struct ipad_config g_cfg;
static bool g_status_pad_boot_set;

static pthread_mutex_t g_policy_lock = PTHREAD_MUTEX_INITIALIZER;
static CFMutableDictionaryRef g_family_cache;
static CFArrayRef g_pref_force_full;
static CFArrayRef g_pref_allow_split;
static CFArrayRef g_pref_allow_slide;

/* System / hardware apps kept in native iPhone X full-screen mode by default. */
static const char *const k_protected_apps[] = {
	"com.apple.Preferences",
	"com.apple.mobilephone",
	"com.apple.camera",
	"com.apple.mobiletimer",
	"com.apple.springboard",
	"com.apple.calculator",
	NULL,
};

static void
say(const char *format, ...)
{
	char line[1024];
	va_list ap;
	int n;

	va_start(ap, format);
	n = vsnprintf(line, sizeof(line), format, ap);
	va_end(ap);
	if (n <= 0) {
		return;
	}
	if (n > (int)sizeof(line) - 1) {
		n = sizeof(line) - 1;
	}
	(void)write(2, line, (size_t)n);
}

static void
dbg(const char *format, ...)
{
	if (!g_cfg.debug) {
		return;
	}
	char line[1024];
	va_list ap;
	int n;

	va_start(ap, format);
	n = vsnprintf(line, sizeof(line), format, ap);
	va_end(ap);
	if (n <= 0) {
		return;
	}
	if (n > (int)sizeof(line) - 1) {
		n = sizeof(line) - 1;
	}
	(void)write(2, line, (size_t)n);
}

static IMP
replace_method_checked(char kind, const char *class_name, const char *selector, uintptr_t expected, IMP replacement)
{
	Class cls = objc_getClass(class_name);
	Method method = NULL;
	IMP original = NULL;

	if (cls != NULL) {
		SEL sel = sel_registerName(selector);
		method = kind == '+' ? class_getClassMethod(cls, sel) : class_getInstanceMethod(cls, sel);
		original = method ? method_getImplementation(method) : NULL;
	}
	if (original == NULL || (uintptr_t)original != expected + cache_slide) {
		say("hakios: ipad: %c[%s %s]: found %#lx, expected %#lx; left alone\n",
		    kind, class_name, selector,
		    original ? (uintptr_t)original - cache_slide : 0UL, expected);
		return NULL;
	}
	method_setImplementation(method, replacement);
	dbg("hakios: ipad: hooked %c[%s %s] (%#lx)\n", kind, class_name, selector, expected);
	return original;
}

/* ---- Optional preferences plist ----------------------------------------------------------------- */

static CFArrayRef
copy_pref_array(CFDictionaryRef dict, CFStringRef key)
{
	CFTypeRef val = CFDictionaryGetValue(dict, key);
	if (val != NULL && CFGetTypeID(val) == CFArrayGetTypeID()) {
		CFRetain(val);
		return (CFArrayRef)val;
	}
	return NULL;
}

static bool
array_contains_cstr(CFArrayRef arr, const char *needle)
{
	if (arr == NULL || needle == NULL || needle[0] == '\0') {
		return false;
	}
	CFIndex count = CFArrayGetCount(arr);
	for (CFIndex i = 0; i < count; i++) {
		CFTypeRef item = CFArrayGetValueAtIndex(arr, i);
		char buf[256];
		if (item != NULL && CFGetTypeID(item) == CFStringGetTypeID() &&
		    CFStringGetCString((CFStringRef)item, buf, sizeof(buf), kCFStringEncodingUTF8) &&
		    strcmp(buf, needle) == 0) {
			return true;
		}
	}
	return false;
}

static void
load_prefs_locked(void)
{
	FILE *fp = fopen(IPAD_PREFS_PATH, "rb");
	if (fp == NULL) {
		return;
	}
	(void)fseek(fp, 0, SEEK_END);
	long len = ftell(fp);
	if (len <= 0 || len > 65536) {
		fclose(fp);
		return;
	}
	(void)fseek(fp, 0, SEEK_SET);
	uint8_t *buf = malloc((size_t)len);
	if (buf == NULL) {
		fclose(fp);
		return;
	}
	size_t got = fread(buf, 1, (size_t)len, fp);
	fclose(fp);
	if (got != (size_t)len) {
		free(buf);
		return;
	}
	CFDataRef data = CFDataCreateWithBytesNoCopy(kCFAllocatorDefault, buf, (CFIndex)len, kCFAllocatorMalloc);
	if (data == NULL) {
		free(buf);
		return;
	}
	CFPropertyListRef plist = CFPropertyListCreateWithData(kCFAllocatorDefault, data, kCFPropertyListImmutable, NULL, NULL);
	CFRelease(data);
	if (plist == NULL || CFGetTypeID(plist) != CFDictionaryGetTypeID()) {
		if (plist != NULL) {
			CFRelease(plist);
		}
		return;
	}
	CFDictionaryRef dict = (CFDictionaryRef)plist;
	g_pref_force_full = copy_pref_array(dict, CFSTR("ForceFullScreen"));
	g_pref_allow_split = copy_pref_array(dict, CFSTR("AllowSplitView"));
	g_pref_allow_slide = copy_pref_array(dict, CFSTR("AllowSlideOver"));

	CFTypeRef p_in = CFDictionaryGetValue(dict, CFSTR("DockBottomInsetPortrait"));
	if (p_in != NULL && CFGetTypeID(p_in) == CFNumberGetTypeID() && g_cfg.dock_inset_portrait <= 0) {
		double v = 0;
		if (CFNumberGetValue((CFNumberRef)p_in, kCFNumberDoubleType, &v) && v >= 0 && v <= 200) {
			g_cfg.dock_inset_portrait = v;
		}
	}
	CFTypeRef l_in = CFDictionaryGetValue(dict, CFSTR("DockBottomInsetLandscape"));
	if (l_in != NULL && CFGetTypeID(l_in) == CFNumberGetTypeID() && g_cfg.dock_inset_landscape <= 0) {
		double v = 0;
		if (CFNumberGetValue((CFNumberRef)l_in, kCFNumberDoubleType, &v) && v >= 0 && v <= 200) {
			g_cfg.dock_inset_landscape = v;
		}
	}
	CFTypeRef sp_in = CFDictionaryGetValue(dict, CFSTR("StatusBarTopPadding"));
	if (sp_in != NULL && CFGetTypeID(sp_in) == CFNumberGetTypeID() && !g_status_pad_boot_set) {
		double v = 0;
		if (CFNumberGetValue((CFNumberRef)sp_in, kCFNumberDoubleType, &v) && v >= 0 && v <= 40) {
			g_cfg.status_pad = v;
		}
	}
	CFRelease(plist);
	say("hakios: ipad: loaded overrides from %s\n", IPAD_PREFS_PATH);
}

/* ---- App classification for iPhone-only compatibility ------------------------------------------- */

enum app_class {
	APP_CLASS_UNKNOWN = 0,
	APP_CLASS_PROTECTED,      /* System/hardware app kept full-screen */
	APP_CLASS_IPHONE_ONLY,    /* UIDeviceFamily contains only 1 (iPhone) */
	APP_CLASS_UNIVERSAL_FULL, /* Universal, UIRequiresFullScreen = true */
	APP_CLASS_UNIVERSAL_MW,   /* Universal, multitasking-capable */
};

static bool
is_protected_bundle(const char *bundle_id)
{
	if (bundle_id == NULL) {
		return false;
	}
	for (unsigned i = 0; k_protected_apps[i] != NULL; i++) {
		if (strcmp(bundle_id, k_protected_apps[i]) == 0) {
			return true;
		}
	}
	return false;
}

static bool
copy_nsstring_cstr(id obj, char *buf, size_t size)
{
	if (obj == nil || buf == NULL || size == 0) {
		return false;
	}
	if (CFGetTypeID((CFTypeRef)obj) != CFStringGetTypeID()) {
		return false;
	}
	return CFStringGetCString((CFStringRef)obj, buf, (CFIndex)size, kCFStringEncodingUTF8);
}

static bool
plist_file_url_read(id url_obj, CFDictionaryRef *out_dict)
{
	*out_dict = NULL;
	if (url_obj == nil) {
		return false;
	}
	SEL path_sel = sel_registerName("path");
	if (!class_respondsToSelector(object_getClass(url_obj), path_sel)) {
		return false;
	}
	id path_obj = ((id (*)(id, SEL))objc_msgSend)(url_obj, path_sel);
	char path[1024];
	if (!copy_nsstring_cstr(path_obj, path, sizeof(path))) {
		return false;
	}
	char plist_path[1152];
	int n = snprintf(plist_path, sizeof(plist_path), "%s/Info.plist", path);
	if (n <= 0 || n >= (int)sizeof(plist_path)) {
		return false;
	}
	FILE *fp = fopen(plist_path, "rb");
	if (fp == NULL) {
		return false;
	}
	(void)fseek(fp, 0, SEEK_END);
	long len = ftell(fp);
	if (len <= 0 || len > 524288) {
		fclose(fp);
		return false;
	}
	(void)fseek(fp, 0, SEEK_SET);
	uint8_t *buf = malloc((size_t)len);
	if (buf == NULL) {
		fclose(fp);
		return false;
	}
	size_t got = fread(buf, 1, (size_t)len, fp);
	fclose(fp);
	if (got != (size_t)len) {
		free(buf);
		return false;
	}
	CFDataRef data = CFDataCreateWithBytesNoCopy(kCFAllocatorDefault, buf, (CFIndex)len, kCFAllocatorMalloc);
	if (data == NULL) {
		free(buf);
		return false;
	}
	CFPropertyListRef pl = CFPropertyListCreateWithData(kCFAllocatorDefault, data, kCFPropertyListImmutable, NULL, NULL);
	CFRelease(data);
	if (pl == NULL || CFGetTypeID(pl) != CFDictionaryGetTypeID()) {
		if (pl != NULL) {
			CFRelease(pl);
		}
		return false;
	}
	*out_dict = (CFDictionaryRef)pl;
	return true;
}

static enum app_class
classify_app_info(id app_info, const char **out_bid, char bid_buf[256])
{
	bid_buf[0] = '\0';
	*out_bid = NULL;
	if (app_info == nil) {
		return APP_CLASS_UNKNOWN;
	}
	Class cls = object_getClass(app_info);
	SEL bid_sel = sel_registerName("bundleIdentifier");
	if (!class_respondsToSelector(cls, bid_sel)) {
		return APP_CLASS_UNKNOWN;
	}
	id bid_obj = ((id (*)(id, SEL))objc_msgSend)(app_info, bid_sel);
	if (!copy_nsstring_cstr(bid_obj, bid_buf, 256)) {
		return APP_CLASS_UNKNOWN;
	}
	*out_bid = bid_buf;

	pthread_mutex_lock(&g_policy_lock);
	if (array_contains_cstr(g_pref_force_full, bid_buf)) {
		pthread_mutex_unlock(&g_policy_lock);
		return APP_CLASS_PROTECTED;
	}
	if (array_contains_cstr(g_pref_allow_split, bid_buf)) {
		pthread_mutex_unlock(&g_policy_lock);
		return APP_CLASS_UNIVERSAL_MW;
	}
	if (g_family_cache != NULL) {
		CFTypeRef cached = CFDictionaryGetValue(g_family_cache, (CFStringRef)bid_obj);
		if (cached != NULL && CFGetTypeID(cached) == CFNumberGetTypeID()) {
			int v = APP_CLASS_UNKNOWN;
			CFNumberGetValue((CFNumberRef)cached, kCFNumberIntType, &v);
			pthread_mutex_unlock(&g_policy_lock);
			return (enum app_class)v;
		}
	}
	pthread_mutex_unlock(&g_policy_lock);

	enum app_class result = APP_CLASS_UNKNOWN;
	if (is_protected_bundle(bid_buf)) {
		result = APP_CLASS_PROTECTED;
	} else {
		SEL url_sel = sel_registerName("bundleURL");
		id url_obj = class_respondsToSelector(cls, url_sel) ? ((id (*)(id, SEL))objc_msgSend)(app_info, url_sel) : nil;
		CFDictionaryRef info = NULL;
		if (plist_file_url_read(url_obj, &info)) {
			bool has_phone = false, has_pad = false, req_full = false;
			CFTypeRef fam = CFDictionaryGetValue(info, CFSTR("UIDeviceFamily"));
			if (fam != NULL && CFGetTypeID(fam) == CFArrayGetTypeID()) {
				CFIndex count = CFArrayGetCount((CFArrayRef)fam);
				for (CFIndex i = 0; i < count; i++) {
					CFTypeRef el = CFArrayGetValueAtIndex((CFArrayRef)fam, i);
					int f = 0;
					if (el != NULL && CFGetTypeID(el) == CFNumberGetTypeID() &&
					    CFNumberGetValue((CFNumberRef)el, kCFNumberIntType, &f)) {
						if (f == 1) has_phone = true;
						if (f == 2) has_pad = true;
					}
				}
			}
			CFTypeRef rf = CFDictionaryGetValue(info, CFSTR("UIRequiresFullScreen"));
			if (rf != NULL && CFGetTypeID(rf) == CFBooleanGetTypeID()) {
				req_full = CFBooleanGetValue((CFBooleanRef)rf);
			}
			CFRelease(info);

			if (has_pad) {
				result = req_full ? APP_CLASS_UNIVERSAL_FULL : APP_CLASS_UNIVERSAL_MW;
			} else if (has_phone) {
				result = APP_CLASS_IPHONE_ONLY;
			}
		}
	}

	if (result != APP_CLASS_UNKNOWN) {
		pthread_mutex_lock(&g_policy_lock);
		if (g_family_cache == NULL) {
			g_family_cache = CFDictionaryCreateMutable(kCFAllocatorDefault, 64,
			    &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
		}
		if (g_family_cache != NULL) {
			int v = (int)result;
			CFNumberRef num = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &v);
			if (num != NULL) {
				CFDictionarySetValue(g_family_cache, (CFStringRef)bid_obj, num);
				CFRelease(num);
			}
		}
		pthread_mutex_unlock(&g_policy_lock);
		dbg("hakios: ipad: classified %s -> %d\n", bid_buf, (int)result);
	}
	return result;
}

static bool
app_allows_slide_over_override(const char *bid)
{
	if (bid == NULL) {
		return false;
	}
	pthread_mutex_lock(&g_policy_lock);
	bool ok = array_contains_cstr(g_pref_allow_slide, bid);
	pthread_mutex_unlock(&g_policy_lock);
	return ok;
}

static id
info_for_sb_application(id app)
{
	if (app == nil) {
		return nil;
	}
	SEL sel = sel_registerName("info");
	if (class_respondsToSelector(object_getClass(app), sel)) {
		return ((id (*)(id, SEL))objc_msgSend)(app, sel);
	}
	return nil;
}

/* ---- Status Bar hook ---------------------------------------------------------------------------- */

static Class (*orig_sb_visual_provider_subclass)(Class, SEL, id, id);
static Class g_ios_vp_cls, g_pad_vp_cls, g_pad_cell_cls, g_pad_nocell_cls;
static Class g_round_vp_cls, g_round_cell_cls, g_round_nocell_cls;
static double (*orig_pad_height)(Class, SEL);
static double (*orig_pad_baseline)(Class, SEL);
static double (*orig_round_height)(Class, SEL);
static double (*orig_round_baseline)(Class, SEL);

static Class
resolve_pad_visual_provider(Class fallback, id screen, id info)
{
	/* The stock Pad provider upgrades itself to RoundedPad/ExternalPad;
	 * calling its override reproduces that choice without bypassing it. */
	if (g_pad_vp_cls == Nil) {
		return fallback;
	}
	SEL sel = sel_registerName("visualProviderSubclassForScreen:visualProviderInfo:");
	Method m = class_getClassMethod(g_pad_vp_cls, sel);
	if (m == NULL) {
		return fallback;
	}
	Class (*chain)(Class, SEL, id, id) = (Class (*)(Class, SEL, id, id))method_getImplementation(m);
	Class resolved = chain(g_pad_vp_cls, sel, screen, info);
	return resolved != Nil ? resolved : fallback;
}

static Class
hook_sb_visual_provider_subclass(Class self, SEL _cmd, id screen, id info)
{
	/* Never intercept subclasses calling super to prevent recursion. */
	if (self == g_pad_vp_cls || self == g_pad_cell_cls || self == g_pad_nocell_cls ||
	    self == g_round_vp_cls || self == g_round_cell_cls || self == g_round_nocell_cls) {
		return orig_sb_visual_provider_subclass ? orig_sb_visual_provider_subclass(self, _cmd, screen, info) : self;
	}
	if (self == g_ios_vp_cls) {
		Class target = resolve_pad_visual_provider(g_pad_vp_cls, screen, info);
		if (g_cfg.status_mode == 2 && g_pad_cell_cls != Nil) {
			target = (target == g_round_vp_cls && g_round_cell_cls != Nil) ? g_round_cell_cls : g_pad_cell_cls;
		} else if (g_cfg.status_mode == 3 && g_pad_nocell_cls != Nil) {
			target = (target == g_round_vp_cls && g_round_nocell_cls != Nil) ? g_round_nocell_cls : g_pad_nocell_cls;
		}
		if (target != Nil) {
			static bool logged;
			if (!logged) {
				logged = true;
				say("hakios: ipad: status bar visual provider -> %s\n", class_getName(target));
			}
			return target;
		}
	}
	return orig_sb_visual_provider_subclass ? orig_sb_visual_provider_subclass(self, _cmd, screen, info) : self;
}

static double
hook_pad_height(Class self, SEL _cmd)
{
	double h = orig_pad_height ? orig_pad_height(self, _cmd) : 20.0;
	return h + g_cfg.status_pad;
}

static double
hook_pad_baseline(Class self, SEL _cmd)
{
	double b = orig_pad_baseline ? orig_pad_baseline(self, _cmd) : 14.0;
	return b + g_cfg.status_pad;
}

static double
hook_round_height(Class self, SEL _cmd)
{
	double h = orig_round_height ? orig_round_height(self, _cmd) : 24.0;
	return h + g_cfg.status_pad;
}

static double
hook_round_baseline(Class self, SEL _cmd)
{
	double b = orig_round_baseline ? orig_round_baseline(self, _cmd) : 16.0;
	return b + g_cfg.status_pad;
}

/* Scale every status bar text style up so the Pad provider's 12pt/15pt fonts
 * remain legible on this phone-sized display. clockFont derives its size from
 * normalFont, so hooking normalFont also enlarges the clock without double
 * scaling. */
#define IPAD_STATUS_FONT_SCALE 1.25

static id
scale_status_font(id font)
{
	if (font == nil) {
		return nil;
	}
	SEL responds = sel_registerName("respondsToSelector:");
	SEL point_sel = sel_registerName("pointSize");
	SEL resized_sel = sel_registerName("fontWithSize:");
	if (!((BOOL (*)(id, SEL, SEL))objc_msgSend)(font, responds, point_sel) ||
	    !((BOOL (*)(id, SEL, SEL))objc_msgSend)(font, responds, resized_sel)) {
		return font;
	}
	double size = ((double (*)(id, SEL))objc_msgSend)(font, point_sel);
	if (size <= 0.0) {
		return font;
	}
	return ((id (*)(id, SEL, double))objc_msgSend)(font, resized_sel, size * IPAD_STATUS_FONT_SCALE);
}

static id (*orig_pad_normal_font)(id, SEL);
static id (*orig_pad_expanded_font)(id, SEL);
static id (*orig_pad_pill_font)(id, SEL);
static id (*orig_pad_pill_small_font)(id, SEL);
static id (*orig_pad_expanded_pill_font)(id, SEL);
static id (*orig_round_pill_font)(id, SEL);
static id (*orig_round_pill_small_font)(id, SEL);

static id
hook_pad_normal_font(id self, SEL _cmd)
{
	return scale_status_font(orig_pad_normal_font ? orig_pad_normal_font(self, _cmd) : nil);
}

static id
hook_pad_expanded_font(id self, SEL _cmd)
{
	return scale_status_font(orig_pad_expanded_font ? orig_pad_expanded_font(self, _cmd) : nil);
}

static id
hook_pad_pill_font(id self, SEL _cmd)
{
	return scale_status_font(orig_pad_pill_font ? orig_pad_pill_font(self, _cmd) : nil);
}

static id
hook_pad_pill_small_font(id self, SEL _cmd)
{
	return scale_status_font(orig_pad_pill_small_font ? orig_pad_pill_small_font(self, _cmd) : nil);
}

static id
hook_pad_expanded_pill_font(id self, SEL _cmd)
{
	return scale_status_font(orig_pad_expanded_pill_font ? orig_pad_expanded_pill_font(self, _cmd) : nil);
}

static id
hook_round_pill_font(id self, SEL _cmd)
{
	return scale_status_font(orig_round_pill_font ? orig_round_pill_font(self, _cmd) : nil);
}

static id
hook_round_pill_small_font(id self, SEL _cmd)
{
	return scale_status_font(orig_round_pill_small_font ? orig_round_pill_small_font(self, _cmd) : nil);
}

/* ---- Platform / Dock / Rotation / Medusa hooks -------------------------------------------------- */

static long
hook_medusa_capabilities(__unused id self, __unused SEL _cmd)
{
	/* 2 = full Split View & Slide Over capability on iOS/iPadOS 16.5 (20F66). */
	return 2;
}

static BOOL
hook_is_round_corner_pad(__unused id self, __unused SEL _cmd)
{
	return YES;
}

static BOOL
hook_workspace_is_medusa_enabled(__unused id self, __unused SEL _cmd)
{
	return YES;
}

/* Grid/floor switcher modifiers index [self appLayouts][index] directly.
 * Routing can hand them a local index past a filtered one-element array
 * during a bottom-edge home gesture, which throws NSRangeException. Clamp
 * the index to the layouts this modifier actually has. */
static ipad_cgrect_t (*orig_coplanar_frame)(id, SEL, unsigned long long);
static ipad_cgrect_t (*orig_home_floor_frame)(id, SEL, unsigned long long);
static ipad_cgrect_t (*orig_grid_floor_frame)(id, SEL, unsigned long long);

static unsigned long long
switcher_app_layout_count(id self)
{
	id layouts = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("appLayouts"));
	if (layouts == nil) {
		return 0;
	}
	return (unsigned long long)((unsigned long long (*)(id, SEL))objc_msgSend)(layouts, sel_registerName("count"));
}

static ipad_cgrect_t
call_clamped_frame(id self, SEL _cmd, unsigned long long index, ipad_cgrect_t (*orig)(id, SEL, unsigned long long))
{
	ipad_cgrect_t zero = {{0.0, 0.0}, {0.0, 0.0}};
	unsigned long long count = switcher_app_layout_count(self);
	if (count == 0) {
		return zero;
	}
	if (index >= count) {
		static bool logged_clamp;
		if (!logged_clamp) {
			logged_clamp = true;
			dbg("hakios: ipad: guarded frameForIndex %llu -> %llu\n", index, count - 1);
		}
		index = count - 1;
	}
	return orig ? orig(self, _cmd, index) : zero;
}

static ipad_cgrect_t
hook_coplanar_frame(id self, SEL _cmd, unsigned long long index)
{
	return call_clamped_frame(self, _cmd, index, orig_coplanar_frame);
}

static ipad_cgrect_t
hook_home_floor_frame(id self, SEL _cmd, unsigned long long index)
{
	return call_clamped_frame(self, _cmd, index, orig_home_floor_frame);
}

static ipad_cgrect_t
hook_grid_floor_frame(id self, SEL _cmd, unsigned long long index)
{
	return call_clamped_frame(self, _cmd, index, orig_grid_floor_frame);
}

static ipad_cgrect_t (*orig_floating_frame)(id, SEL, long long, long long, ipad_cgrect_t);

static ipad_cgrect_t
hook_floating_frame(id self, SEL _cmd, long long orientation, long long configuration, ipad_cgrect_t bounds)
{
	ipad_cgrect_t frame = orig_floating_frame(self, _cmd, orientation, configuration, bounds);
	/* iPadOS sizes Slide Over for a tablet panel; on this phone-width display
	 * the default floating window covers nearly the whole screen.  Keep the
	 * same center and halve both dimensions (about a quarter of the area). */
	double w = frame.size.width * 0.5;
	double h = frame.size.height * 0.5;
	frame.origin.x += (frame.size.width - w) * 0.5;
	frame.origin.y += (frame.size.height - h) * 0.5;
	frame.size.width = w;
	frame.size.height = h;
	return frame;
}

static long (*orig_switcher_style)(id, SEL);

static long
hook_switcher_style(id self, SEL _cmd)
{
	/* Raw switcher style 0 goes through SBFEffectiveDeviceClass(), which
	 * reports iPhone and picks SBDeckSwitcherViewController while the Pad
	 * idiom below selects the iPad root modifier.  Force the grid style so
	 * both halves of the switcher match (SBGridSwitcherViewController plus
	 * SBiPadOSPlatformSwitcherModifier). */
	long style = orig_switcher_style ? orig_switcher_style(self, _cmd) : 0;
	if (style == 0) {
		static bool logged_style;
		if (!logged_style) {
			logged_style = true;
			dbg("hakios: ipad: switcherStyle 0 -> 2 (grid)\n");
		}
		return 2;
	}
	return style;
}

static long (*orig_uid_device_idiom)(id, SEL);

static long
hook_uid_device_idiom(id self, SEL _cmd)
{
	/* Pad idiom is needed only at a few SpringBoard multitasking call sites:
	 *  - -[SBFullScreenSwitcherSceneLiveContentOverlay configureWithWorkspaceEntity:...]
	 *    (picks SBMedusaDecoratedDeviceApplicationSceneViewController for the
	 *    top affordance and Split View);
	 *  - -[SBMainSwitcherControllerCoordinator _loadContentViewControllerIfNecessaryForWindowScene:]
	 *    (picks SBiPadOSPlatformSwitcherModifier instead of the fullscreen-only
	 *    iPhone switcher root modifier);
	 *  - -[SBAppSwitcherSettings effectiveSwitcherStyle]
	 *    (chooses the grid/iPad multitasking modifier class instead of deck/iPhone).
	 * Returning Pad globally in SpringBoard makes UIKit take iPad-only paths
	 * (legacy poster snapshot rendering), which crashes on this iPhone-X shared
	 * cache. */
	uintptr_t caller = (uintptr_t)__builtin_return_address(0);
	if (caller == cache_slide + ADDR_SB_OVERLAY_IDIOM_RET) {
		static bool logged_overlay;
		if (!logged_overlay) {
			logged_overlay = true;
			dbg("hakios: ipad: UIDevice userInterfaceIdiom -> Pad (overlay configure)\n");
		}
		return 1; /* UIUserInterfaceIdiomPad */
	}
	if (caller == cache_slide + ADDR_SB_SWITCHER_ROOT_IDIOM_RET) {
		static bool logged_root;
		if (!logged_root) {
			logged_root = true;
			dbg("hakios: ipad: UIDevice userInterfaceIdiom -> Pad (switcher root)\n");
		}
		return 1; /* UIUserInterfaceIdiomPad */
	}
	if (caller == cache_slide + ADDR_SB_SWITCHER_STYLE_IDIOM_RET) {
		static bool logged_style_legacy;
		if (!logged_style_legacy) {
			logged_style_legacy = true;
			dbg("hakios: ipad: UIDevice userInterfaceIdiom -> Pad (switcher style)\n");
		}
		return 1; /* UIUserInterfaceIdiomPad */
	}
	if (caller == cache_slide + ADDR_SB_SWITCHER_EFFECTIVE_STYLE_IDIOM_RET) {
		static bool logged_effective;
		if (!logged_effective) {
			logged_effective = true;
			dbg("hakios: ipad: UIDevice userInterfaceIdiom -> Pad (effective switcher style)\n");
		}
		return 1; /* UIUserInterfaceIdiomPad */
	}
	return orig_uid_device_idiom ? orig_uid_device_idiom(self, _cmd) : 0; /* Phone */
}

static BOOL
hook_floating_dock_supported_cls(__unused Class self, __unused SEL _cmd)
{
	return YES;
}

static BOOL
hook_floating_dock_supported_inst(__unused id self, __unused SEL _cmd, __unused id icon_manager)
{
	return YES;
}

static long
hook_home_screen_rotation_style(__unused id self, __unused SEL _cmd)
{
	/* 2 = UIKit rotation style (supports portrait <-> landscape Home Screen). */
	return 2;
}

static BOOL
hook_home_screen_rotation_wants_uikit(__unused id self, __unused SEL _cmd)
{
	return YES;
}

/* ---- Grid layout bottom inset hooks (avoid Floating Dock overlap) ------------------------------- */

static ipad_edge_insets_t (*orig_portrait_insets)(id, SEL);
static ipad_edge_insets_t (*orig_landscape_insets)(id, SEL);

static ipad_edge_insets_t
hook_portrait_insets(id self, SEL _cmd)
{
	ipad_edge_insets_t in = orig_portrait_insets(self, _cmd);
	if (g_cfg.dock_inset_portrait > 0 && in.bottom < g_cfg.dock_inset_portrait) {
		in.bottom = g_cfg.dock_inset_portrait;
	}
	return in;
}

static ipad_edge_insets_t
hook_landscape_insets(id self, SEL _cmd)
{
	ipad_edge_insets_t in = orig_landscape_insets(self, _cmd);
	if (g_cfg.dock_inset_landscape > 0 && in.bottom < g_cfg.dock_inset_landscape) {
		in.bottom = g_cfg.dock_inset_landscape;
	}
	return in;
}

/* ---- iPhone-only app compatibility guard hooks -------------------------------------------------- */

static BOOL (*orig_sbapp_is_medusa_capable)(id, SEL);
static BOOL (*orig_sbapp_supports_mw)(id, SEL, unsigned long long, id);
static BOOL (*orig_sbappinfo_wants_fullscreen)(id, SEL);
static BOOL (*orig_sbappinfo_supports_mw)(id, SEL);

static BOOL
hook_sbapp_is_medusa_capable(id self, SEL _cmd)
{
	char bid_buf[256];
	const char *bid = NULL;
	enum app_class kind = classify_app_info(info_for_sb_application(self), &bid, bid_buf);

	if (kind == APP_CLASS_PROTECTED || kind == APP_CLASS_UNIVERSAL_FULL) {
		return NO;
	}
	if (kind == APP_CLASS_IPHONE_ONLY) {
		return app_allows_slide_over_override(bid) ? YES : NO;
	}
	if (kind == APP_CLASS_UNIVERSAL_MW) {
		return YES;
	}
	return orig_sbapp_is_medusa_capable ? orig_sbapp_is_medusa_capable(self, _cmd) : NO;
}

static BOOL
hook_sbapp_supports_mw(id self, SEL _cmd, unsigned long long style, id display_identity)
{
	char bid_buf[256];
	const char *bid = NULL;
	enum app_class kind = classify_app_info(info_for_sb_application(self), &bid, bid_buf);
	bool eligible = kind == APP_CLASS_UNIVERSAL_MW ||
	    (kind == APP_CLASS_IPHONE_ONLY && app_allows_slide_over_override(bid));

	if (!eligible) {
		return NO;
	}
	/* Style 1 is Medusa Split View; style 2 is Chamois, whose answer also
	 * depends on the app's alwaysMaximizedInChamois list. */
	if (style == 1) {
		return YES;
	}
	return orig_sbapp_supports_mw ? orig_sbapp_supports_mw(self, _cmd, style, display_identity) : YES;
}

static BOOL
hook_sbappinfo_wants_fullscreen(id self, SEL _cmd)
{
	char bid_buf[256];
	const char *bid = NULL;
	enum app_class kind = classify_app_info(self, &bid, bid_buf);

	if (kind == APP_CLASS_PROTECTED || kind == APP_CLASS_UNIVERSAL_FULL) {
		return YES;
	}
	if (kind == APP_CLASS_UNIVERSAL_MW) {
		return NO;
	}
	if (kind == APP_CLASS_IPHONE_ONLY) {
		return app_allows_slide_over_override(bid) ? NO : YES;
	}
	return orig_sbappinfo_wants_fullscreen ? orig_sbappinfo_wants_fullscreen(self, _cmd) : YES;
}

static BOOL
hook_sbappinfo_supports_mw(id self, SEL _cmd)
{
	char bid_buf[256];
	const char *bid = NULL;
	enum app_class kind = classify_app_info(self, &bid, bid_buf);

	if (kind == APP_CLASS_PROTECTED || kind == APP_CLASS_UNIVERSAL_FULL) {
		return NO;
	}
	if (kind == APP_CLASS_UNIVERSAL_MW) {
		return YES;
	}
	if (kind == APP_CLASS_IPHONE_ONLY) {
		return app_allows_slide_over_override(bid) ? YES : NO;
	}
	return orig_sbappinfo_supports_mw ? orig_sbappinfo_supports_mw(self, _cmd) : NO;
}

/* ---- Boot-arg parsing and initialization -------------------------------------------------------- */

static void
load_boot_config(void)
{
	char args[2048] = "";
	size_t size = sizeof(args) - 1;
	if (sysctlbyname("kern.bootargs", args, &size, NULL, 0) != 0) {
		return;
	}
	g_cfg.master = boot_arg_number(args, "ipad_ui=");
	g_cfg.status_mode = boot_arg_number_default(args, "ipad_status=", g_cfg.master ? 1 : 0);
	g_cfg.dock = boot_arg_number_default(args, "ipad_dock=", g_cfg.master ? 1 : 0);
	g_cfg.medusa = boot_arg_number_default(args, "ipad_medusa=", g_cfg.master ? 1 : 0);
	g_cfg.rotate = boot_arg_number_default(args, "ipad_rotate=", (g_cfg.master || g_cfg.dock) ? 1 : 0);
	g_cfg.debug = boot_arg_number(args, "ipad_debug=");

	const char *pad_arg = strstr(args, "ipad_status_pad=");
	if (pad_arg != NULL && (pad_arg == args || isspace((unsigned char)pad_arg[-1]))) {
		g_status_pad_boot_set = true;
	}
	g_cfg.status_pad = boot_arg_number_default(args, "ipad_status_pad=", g_cfg.status_mode ? 12 : 0);
	if (g_cfg.status_pad > 40) {
		g_cfg.status_pad = 40;
	}

	unsigned inset_p = boot_arg_number_default(args, "ipad_dock_inset_p=", 0);
	unsigned inset_l = boot_arg_number_default(args, "ipad_dock_inset_l=", 0);
	if (inset_p > 0 && inset_p <= 200) {
		g_cfg.dock_inset_portrait = (double)inset_p;
	}
	if (inset_l > 0 && inset_l <= 200) {
		g_cfg.dock_inset_landscape = (double)inset_l;
	}
}

__attribute__((constructor))
static void
hakios_ipad_init(void)
{
	const char *prog = getprogname();
	if (prog == NULL || strcmp(prog, "SpringBoard") != 0) {
		return;
	}
	load_boot_config();
	if (!g_cfg.status_mode && !g_cfg.dock && !g_cfg.medusa && !g_cfg.rotate) {
		return;
	}

	size_t cache_len = 0;
	const void *cache_base = _dyld_get_shared_cache_range(&cache_len);
	if (cache_base == NULL) {
		say("hakios: ipad: no dyld shared cache range; skipping\n");
		return;
	}
	cache_slide = (uintptr_t)cache_base - CACHE_BASE;

	pthread_mutex_lock(&g_policy_lock);
	load_prefs_locked();
	pthread_mutex_unlock(&g_policy_lock);

	bool ok_status = false, ok_dock = false, ok_medusa = false, ok_rot = false, ok_guard = false;

	if (g_cfg.status_mode != 0) {
		g_ios_vp_cls = objc_getClass("_UIStatusBarVisualProvider_iOS");
		g_pad_vp_cls = objc_getClass("_UIStatusBarVisualProvider_Pad");
		g_pad_cell_cls = objc_getClass("_UIStatusBarVisualProvider_Pad_ForcedCellular");
		g_pad_nocell_cls = objc_getClass("_UIStatusBarVisualProvider_Pad_ForcedNoCell");
		g_round_vp_cls = objc_getClass("_UIStatusBarVisualProvider_RoundedPad");
		g_round_cell_cls = objc_getClass("_UIStatusBarVisualProvider_RoundedPad_ForcedCellular");
		g_round_nocell_cls = objc_getClass("_UIStatusBarVisualProvider_RoundedPad_ForcedNoCell");
		orig_sb_visual_provider_subclass = (Class (*)(Class, SEL, id, id))replace_method_checked(
		    '+', "_UIStatusBarVisualProvider_iOS", "visualProviderSubclassForScreen:visualProviderInfo:",
		    ADDR_SBSTATUSBAR_IOS_SUBCLASS, (IMP)hook_sb_visual_provider_subclass);
		bool pad_ok = true;
		if (g_cfg.status_pad > 0) {
			orig_pad_height = (double (*)(Class, SEL))replace_method_checked(
			    '+', "_UIStatusBarVisualProvider_Pad", "height",
			    ADDR_SBSTATUSBAR_PAD_HEIGHT, (IMP)hook_pad_height);
			orig_pad_baseline = (double (*)(Class, SEL))replace_method_checked(
			    '+', "_UIStatusBarVisualProvider_Pad", "baselineOffset",
			    ADDR_SBSTATUSBAR_PAD_BASELINE, (IMP)hook_pad_baseline);
			orig_round_height = (double (*)(Class, SEL))replace_method_checked(
			    '+', "_UIStatusBarVisualProvider_RoundedPad", "height",
			    ADDR_SBSTATUSBAR_ROUND_HEIGHT, (IMP)hook_round_height);
			orig_round_baseline = (double (*)(Class, SEL))replace_method_checked(
			    '+', "_UIStatusBarVisualProvider_RoundedPad", "baselineOffset",
			    ADDR_SBSTATUSBAR_ROUND_BASELINE, (IMP)hook_round_baseline);
			pad_ok = orig_pad_height != NULL && orig_pad_baseline != NULL &&
			    orig_round_height != NULL && orig_round_baseline != NULL;
		}
		orig_pad_normal_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_Pad", "normalFont",
		    ADDR_SBSTATUSBAR_PAD_NORMAL_FONT, (IMP)hook_pad_normal_font);
		orig_pad_expanded_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_Pad", "expandedFont",
		    ADDR_SBSTATUSBAR_PAD_EXPANDED_FONT, (IMP)hook_pad_expanded_font);
		orig_pad_pill_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_Pad", "pillFont",
		    ADDR_SBSTATUSBAR_PAD_PILL_FONT, (IMP)hook_pad_pill_font);
		orig_pad_pill_small_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_Pad", "pillSmallFont",
		    ADDR_SBSTATUSBAR_PAD_PILL_SMALL_FONT, (IMP)hook_pad_pill_small_font);
		orig_pad_expanded_pill_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_Pad", "expandedPillFont",
		    ADDR_SBSTATUSBAR_PAD_EXPANDED_PILL_FONT, (IMP)hook_pad_expanded_pill_font);
		orig_round_pill_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_RoundedPad", "pillFont",
		    ADDR_SBSTATUSBAR_ROUND_PILL_FONT, (IMP)hook_round_pill_font);
		orig_round_pill_small_font = (id (*)(id, SEL))replace_method_checked(
		    '-', "_UIStatusBarVisualProvider_RoundedPad", "pillSmallFont",
		    ADDR_SBSTATUSBAR_ROUND_PILL_SMALL_FONT, (IMP)hook_round_pill_small_font);
		bool font_ok = orig_pad_normal_font != NULL && orig_pad_expanded_font != NULL &&
		    orig_pad_pill_font != NULL && orig_pad_pill_small_font != NULL &&
		    orig_pad_expanded_pill_font != NULL && orig_round_pill_font != NULL &&
		    orig_round_pill_small_font != NULL;
		ok_status = orig_sb_visual_provider_subclass != NULL && g_pad_vp_cls != Nil &&
		    pad_ok && font_ok;
	}

	if (g_cfg.dock != 0) {
		IMP a = replace_method_checked('+', "SBFloatingDockController", "isFloatingDockSupported",
		    ADDR_FLOATING_DOCK_SUPPORTED, (IMP)hook_floating_dock_supported_cls);
		IMP b = replace_method_checked('-', "SBIconController", "isFloatingDockSupportedForIconManager:",
		    ADDR_ICON_CTRL_DOCK_SUPPORTED, (IMP)hook_floating_dock_supported_inst);
		ok_dock = a != NULL && b != NULL;

		if (g_cfg.dock_inset_portrait > 0) {
			orig_portrait_insets = (ipad_edge_insets_t (*)(id, SEL))replace_method_checked(
			    '-', "SBIconListGridLayoutConfiguration", "portraitLayoutInsets",
			    ADDR_GRID_PORTRAIT_INSETS, (IMP)hook_portrait_insets);
		}
		if (g_cfg.dock_inset_landscape > 0) {
			orig_landscape_insets = (ipad_edge_insets_t (*)(id, SEL))replace_method_checked(
			    '-', "SBIconListGridLayoutConfiguration", "landscapeLayoutInsets",
			    ADDR_GRID_LANDSCAPE_INSETS, (IMP)hook_landscape_insets);
		}
	}

	if (g_cfg.medusa != 0) {
		IMP m = replace_method_checked('-', "SBPlatformController", "medusaCapabilities",
		    ADDR_SBPLATFORM_MEDUSA_CAP, (IMP)hook_medusa_capabilities);
		IMP rcp = replace_method_checked('-', "SBPlatformController", "isRoundCornerPad",
		    ADDR_SBPLATFORM_ROUND_PAD, (IMP)hook_is_round_corner_pad);
		IMP ws = replace_method_checked('-', "SBMainWorkspace", "isMedusaEnabled",
		    ADDR_SBMAINWORKSPACE_MEDUSA, (IMP)hook_workspace_is_medusa_enabled);
		orig_uid_device_idiom = (long (*)(id, SEL))replace_method_checked(
		    '-', "UIDevice", "userInterfaceIdiom",
		    ADDR_UIDEVICE_IDIOM, (IMP)hook_uid_device_idiom);
		orig_switcher_style = (long (*)(id, SEL))replace_method_checked(
		    '-', "SBAppSwitcherSettings", "switcherStyle",
		    ADDR_SBAPP_SWITCHER_STYLE, (IMP)hook_switcher_style);
		orig_floating_frame = (ipad_cgrect_t (*)(id, SEL, long long, long long, ipad_cgrect_t))replace_method_checked(
		    '-', "SBDisplayItemLayoutAttributesCalculator",
		    "frameForFloatingAppLayoutInInterfaceOrientation:floatingConfiguration:bounds:",
		    ADDR_SB_DISPLAY_LAYOUT_CALC, (IMP)hook_floating_frame);
		orig_coplanar_frame = (ipad_cgrect_t (*)(id, SEL, unsigned long long))replace_method_checked(
		    '-', "SBCoplanarSwitcherModifier", "frameForIndex",
		    ADDR_SB_COPLANAR_FRAME, (IMP)hook_coplanar_frame);
		orig_home_floor_frame = (ipad_cgrect_t (*)(id, SEL, unsigned long long))replace_method_checked(
		    '-', "_SBHomeScreenFloorSwitcherModifier", "frameForIndex",
		    ADDR_SB_HOME_FLOOR_FRAME, (IMP)hook_home_floor_frame);
		orig_grid_floor_frame = (ipad_cgrect_t (*)(id, SEL, unsigned long long))replace_method_checked(
		    '-', "_SBGridFloorSwitcherModifier", "frameForIndex",
		    ADDR_SB_GRID_FLOOR_FRAME, (IMP)hook_grid_floor_frame);
		ok_medusa = m != NULL && rcp != NULL && ws != NULL &&
		    orig_uid_device_idiom != NULL && orig_switcher_style != NULL &&
		    orig_floating_frame != NULL &&
		    orig_coplanar_frame != NULL && orig_home_floor_frame != NULL &&
		    orig_grid_floor_frame != NULL;

		orig_sbapp_is_medusa_capable = (BOOL (*)(id, SEL))replace_method_checked(
		    '-', "SBApplication", "isMedusaCapable",
		    ADDR_SBAPP_IS_MEDUSA_CAPABLE, (IMP)hook_sbapp_is_medusa_capable);
		orig_sbapp_supports_mw = (BOOL (*)(id, SEL, unsigned long long, id))replace_method_checked(
		    '-', "SBApplication", "supportsMultiWindowLayoutsForSwitcherWindowManagementStyle:displayIdentity:",
		    ADDR_SBAPP_SUPPORTS_MULTIWIN, (IMP)hook_sbapp_supports_mw);
		orig_sbappinfo_wants_fullscreen = (BOOL (*)(id, SEL))replace_method_checked(
		    '-', "SBApplicationInfo", "wantsFullScreen",
		    ADDR_SBAPPINFO_WANTS_FULLSCREEN, (IMP)hook_sbappinfo_wants_fullscreen);
		orig_sbappinfo_supports_mw = (BOOL (*)(id, SEL))replace_method_checked(
		    '-', "SBApplicationInfo", "supportsMultiwindow",
		    ADDR_SBAPPINFO_SUPPORTS_MW, (IMP)hook_sbappinfo_supports_mw);
		ok_guard = orig_sbapp_is_medusa_capable != NULL && orig_sbappinfo_wants_fullscreen != NULL;
	}

	if (g_cfg.rotate != 0) {
		IMP r1 = replace_method_checked('-', "SpringBoard", "homeScreenRotationStyle",
		    ADDR_SB_HOME_ROT_STYLE, (IMP)hook_home_screen_rotation_style);
		IMP r2 = replace_method_checked('-', "SpringBoard", "homeScreenRotationStyleWantsUIKitRotation",
		    ADDR_SB_HOME_ROT_WANTS_UIKIT, (IMP)hook_home_screen_rotation_wants_uikit);
		ok_rot = r1 != NULL && r2 != NULL;
	}

	say("hakios: ipad: status=%s(%u,pad=%.1f) dock=%s medusa=%s rotate=%s iphone_guard=%s (insets p=%.0f l=%.0f)\n",
	    ok_status ? "ok" : (g_cfg.status_mode ? "FAIL" : "off"), g_cfg.status_mode, g_cfg.status_pad,
	    ok_dock ? "ok" : (g_cfg.dock ? "FAIL" : "off"),
	    ok_medusa ? "ok" : (g_cfg.medusa ? "FAIL" : "off"),
	    ok_rot ? "ok" : (g_cfg.rotate ? "FAIL" : "off"),
	    ok_guard ? "ok" : (g_cfg.medusa ? "FAIL" : "off"),
	    g_cfg.dock_inset_portrait, g_cfg.dock_inset_landscape);
}
