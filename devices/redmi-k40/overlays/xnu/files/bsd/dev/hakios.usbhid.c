/*
 * USB keyboards and mice in host mode (otg=3, hakios.usbhost.c): the HID class driver of the libpayload stack there
 * (its usb_hid_init()), written for this port. (2026-12-01)
 *
 * Boot protocol only, which every keyboard and mouse has (HID 1.11 appendix B): SET_PROTOCOL(boot) and SET_IDLE(0),
 * then the interrupt IN endpoint polled through libpayload's interrupt queue. A keyboard's report: modifier bits, a
 * reserved byte, up to six key usages (page 7); a mouse's: buttons, X, Y and, with most mice, a wheel byte.
 *
 * What reaches iOS goes the way a Bluetooth keyboard's and mouse's already do (bt_hid, inject_bthid.c): records of
 * /dev/hakios-touch that libhakios.dylib in backboardd makes keyboard and pointer events of (inject.c send_bthid):
 *   a key:      BUTTON_DOWN / BUTTON_UP, finger 0x11000000 | page << 16 | usage
 *   the pointer: BUTTON_DOWN, finger 0x12000000 | buttons, x = 32768 + dX, y = 32768 + dY
 *   the wheel:  BUTTON_DOWN, finger 0x13000000, x = 32768 + pan, y = 32768 + wheel
 *   how many:   BUTTON_UP, finger 0x14000000 | 1 (keyboards) or 2 (mice), x = how many of them are in now -- at each
 *               one's start and end, so that iOS's service goes when the last one does (12-01, the owner: with the
 *               keyboard unplugged iOS still had one, and Notes gave no software keyboard)
 * (Bluetooth's kinds 0x01..0x03 with 0x10000000 set: inject.c makes "USB keyboard" and "USB mouse" services of them.)
 * The lock lights: iOS's (inject.c writes them as HAKIOS_OUTPUT records: hakios_usbhid_set_leds()), sent to each
 * keyboard with SET_REPORT(Output) by the host thread; Num Lock on (iOS has no Num Lock: the keypad types digits).
 * Until iOS has said any, Caps Lock's light follows the key here.
 * The log counts reports and keys and never says which keys.
 */
#include <stdarg.h>
#include <sys/systm.h>
#include <sys/hakios.input.h>

#include "hakios.lp.usb.h"

void hakios_usbhost_counts(uint64_t *reports, uint64_t *keys, uint64_t *moves);

#define HID_SET_REPORT          0x09
#define HID_SET_IDLE            0x0a
#define HID_SET_PROTOCOL        0x0b
#define HID_PROTOCOL_BOOT       0
#define HID_REPORT_OUTPUT       2
#define KEY_PAGE                7u
#define USAGE_CAPS_LOCK         0x39
#define LED_NUM_LOCK            0x01
#define LED_CAPS_LOCK           0x02
#define USB_RECORD              0x10000000u     /* (inject.c: services of their own, "USB keyboard"/"USB mouse") */
#define KEY_RECORD(usage)       (USB_RECORD | 0x01000000u | KEY_PAGE << 16 | (usage))
#define POINTER_RECORD(buttons) (USB_RECORD | 0x02000000u | ((buttons) & 0xffffu))
#define SCROLL_RECORD           (USB_RECORD | 0x03000000u)
#define PRESENCE_RECORD(kind)   (USB_RECORD | 0x04000000u | (uint32_t)(kind))
#define QUEUE_REPORTS           8

enum kind { KEYBOARD = 1, MOUSE = 2 };

struct hid {
	enum kind kind;
	endpoint_t *in;
	void *queue;
	int size;
	int interface;
	int leds_sent;          /* the lights this keyboard was last sent; -1: none yet */
	bool leds_refused;
	u8 last[8];             /* the keyboard's previous report */
};

static uint64_t count_reports, count_keys, count_moves, count_devices;
static unsigned present[3];                     /* how many keyboards ([1]) and mice ([2]) are in */
static volatile uint32_t leds_wanted = LED_NUM_LOCK;
static volatile bool leds_from_ios;             /* iOS has said its lights: Caps Lock no longer toggled here */

/* (HAKIOS_OUTPUT_USB_LEDS from inject.c, any thread: the host thread sends them, in hid_poll) */
void
hakios_usbhid_set_leds(uint32_t leds)
{
	leds_from_ios = true;
	leds_wanted = (leds & 0x1f) | LED_NUM_LOCK;
}

static void
say_present(enum kind kind)
{
	hakios_touch_post(HAKIOS_BUTTON_UP, PRESENCE_RECORD(kind), present[kind], 0);
}

void
hakios_usbhost_counts(uint64_t *reports, uint64_t *keys, uint64_t *moves)
{
	*reports = count_reports;
	*keys = count_keys;
	*moves = count_moves;
}

static bool
held(const u8 *report, u8 usage)
{
	for (int i = 2; i < 8; i++) {
		if (report[i] == usage) {
			return true;
		}
	}
	return false;
}

static void
keyboard_report(struct hid *h, const u8 *r)
{
	/* (1: "rollover": more keys than the report has room for -- nothing to read in it) */
	if (r[2] == 1) {
		return;
	}
	for (int bit = 0; bit < 8; bit++) {
		bool was = h->last[0] & (1u << bit), now = r[0] & (1u << bit);

		if (was != now) {
			hakios_touch_post(now ? HAKIOS_BUTTON_DOWN : HAKIOS_BUTTON_UP, KEY_RECORD(0xe0u + (unsigned)bit), 0, 0);
			count_keys += now;
		}
	}
	for (int i = 2; i < 8; i++) {
		if (h->last[i] > 3 && !held(r, h->last[i])) {
			hakios_touch_post(HAKIOS_BUTTON_UP, KEY_RECORD(h->last[i]), 0, 0);
		}
	}
	for (int i = 2; i < 8; i++) {
		if (r[i] > 3 && !held(h->last, r[i])) {
			hakios_touch_post(HAKIOS_BUTTON_DOWN, KEY_RECORD(r[i]), 0, 0);
			count_keys++;
			if (r[i] == USAGE_CAPS_LOCK && !leds_from_ios) {
				leds_wanted ^= LED_CAPS_LOCK;   /* (until iOS says its own: see the top) */
			}
		}
	}
	memcpy(h->last, r, 8);
}

/* the lock lights to a keyboard: SET_REPORT(Output, report 0), one byte (the boot protocol's) */
static void
send_leds(usbdev_t *dev, struct hid *h)
{
	u8 leds = (u8)leds_wanted;
	dev_req_t dr = {
		.bmRequestType = gen_bmRequestType(host_to_device, class_type, iface_recp),
		.bRequest = HID_SET_REPORT,
		.wValue = HID_REPORT_OUTPUT << 8,
		.wIndex = (unsigned short)h->interface,
		.wLength = 1,
	};

	h->leds_sent = leds;    /* (once per change, answered or not: a keyboard without lights may refuse it) */
	if (dev->controller->control(dev, OUT, sizeof(dr), &dr, 1, &leds) < 0 && !h->leds_refused) {
		h->leds_refused = true;
		lp_say("usbhid: device %d: its lights refused (SET_REPORT)\n", dev->address);
	}
}

static void
mouse_report(struct hid *h, const u8 *r)
{
	int dx = (s8)r[1], dy = (s8)r[2], wheel = (s8)r[3];        /* (0 where a mouse sends three bytes) */

	hakios_touch_post(HAKIOS_BUTTON_DOWN, POINTER_RECORD(r[0] & 0x1f), (uint32_t)(32768 + dx), (uint32_t)(32768 + dy));
	count_moves++;
	if (wheel != 0) {
		hakios_touch_post(HAKIOS_BUTTON_DOWN, SCROLL_RECORD, 32768, (uint32_t)(32768 + wheel));
	}
}

static void
hid_poll(usbdev_t *dev)
{
	struct hid *h = dev->data;
	const u8 *report;

	if (h == NULL || h->queue == NULL) {
		return;
	}
	while ((report = dev->controller->poll_intr_queue(h->queue)) != NULL) {
		count_reports++;
		if (h->kind == KEYBOARD) {
			keyboard_report(h, report);
		} else {
			mouse_report(h, report);
		}
	}
	if (h->kind == KEYBOARD && h->leds_sent != (int)leds_wanted) {
		send_leds(dev, h);
	}
}

static void
hid_destroy(usbdev_t *dev)
{
	struct hid *h = dev->data;

	if (h == NULL) {
		return;
	}
	if (h->kind == KEYBOARD) {
		/* keys still down when it went: let go of them, or iOS keeps repeating one */
		u8 none[8] = { 0 };

		keyboard_report(h, none);
	} else {
		/* buttons still down: let go of them (no motion) */
		hakios_touch_post(HAKIOS_BUTTON_DOWN, POINTER_RECORD(0), 32768, 32768);
	}
	if (h->queue != NULL) {
		dev->controller->destroy_intr_queue(h->in, h->queue);
	}
	if (present[h->kind] > 0) {
		present[h->kind]--;
	}
	say_present(h->kind);
	lp_say("usbhid: device %d (a %s) gone; %u %s left\n", dev->address, h->kind == KEYBOARD ? "keyboard" : "mouse",
	    present[h->kind], h->kind == KEYBOARD ? "keyboards" : "mice");
	free(h);
	dev->data = NULL;
}

static int
class_request(usbdev_t *dev, int request, int value, int interface)
{
	dev_req_t dr = {
		.bmRequestType = gen_bmRequestType(host_to_device, class_type, iface_recp),
		.bRequest = (unsigned char)request,
		.wValue = (unsigned short)value,
		.wIndex = (unsigned short)interface,
		.wLength = 0,
	};

	return dev->controller->control(dev, OUT, sizeof(dr), &dr, 0, NULL);
}

void
usb_hid_init(usbdev_t *dev)
{
	configuration_descriptor_t *cd = dev->configuration;
	const u8 *p = (const u8 *)cd, *end;
	const interface_descriptor_t *intf = NULL;
	struct hid *h;
	enum kind kind;

	dev->init = usb_nop_init;
	dev->destroy = hid_destroy;
	dev->poll = hid_poll;
	dev->data = NULL;
	if (cd == NULL) {
		return;
	}
	/* (the interface libpayload chose: the first of the configuration) */
	for (end = p + cd->wTotalLength, p += cd->bLength; p + 2 <= end && p[0] != 0 && p + p[0] <= end; p += p[0]) {
		if (p[1] == DT_INTF && p[0] >= sizeof(interface_descriptor_t)) {
			intf = (const interface_descriptor_t *)p;
			break;
		}
	}
	if (intf == NULL || intf->bInterfaceClass != 3) {
		lp_say("usbhid: device %d: no HID interface found\n", dev->address);
		return;
	}
	if (intf->bInterfaceSubClass != 1 || (intf->bInterfaceProtocol != 1 && intf->bInterfaceProtocol != 2)) {
		lp_say("usbhid: device %d (%04x:%04x): a HID without the boot protocol (subclass %u, protocol %u): not "
		    "driven here\n", dev->address, dev->descriptor->idVendor, dev->descriptor->idProduct,
		    intf->bInterfaceSubClass, intf->bInterfaceProtocol);
		return;
	}
	kind = intf->bInterfaceProtocol == 1 ? KEYBOARD : MOUSE;
	if ((h = calloc(1, sizeof(*h))) == NULL) {
		return;
	}
	h->kind = kind;
	h->interface = intf->bInterfaceNumber;
	h->leds_sent = -1;
	for (int i = 1; i < dev->num_endp; i++) {
		if (dev->endpoints[i].type == INTERRUPT && dev->endpoints[i].direction == IN) {
			h->in = &dev->endpoints[i];
			break;
		}
	}
	if (h->in == NULL) {
		lp_say("usbhid: device %d: no interrupt IN endpoint\n", dev->address);
		free(h);
		return;
	}
	if (class_request(dev, HID_SET_PROTOCOL, HID_PROTOCOL_BOOT, intf->bInterfaceNumber) < 0) {
		lp_say("usbhid: device %d: SET_PROTOCOL(boot) refused; going on with what it sends\n", dev->address);
	}
	if (kind == KEYBOARD) {
		(void)class_request(dev, HID_SET_IDLE, 0, intf->bInterfaceNumber);      /* (a report on changes only) */
	}
	/*
	 * A transfer of the endpoint's whole packet: a device that ignores SET_PROTOCOL and sends a longer report than the
	 * boot one would otherwise overrun a shorter one (babble). Only its first bytes are read; libpayload zeroes what
	 * did not come.
	 */
	h->size = h->in->maxpacketsize > 64 ? 64 : h->in->maxpacketsize;
	if (h->size < 8) {
		h->size = 8;
	}
	h->queue = dev->controller->create_intr_queue(h->in, h->size, QUEUE_REPORTS, h->in->interval);
	if (h->queue == NULL) {
		lp_say("usbhid: device %d: its interrupt queue could not be made\n", dev->address);
		free(h);
		return;
	}
	dev->data = h;
	count_devices++;
	present[kind]++;
	say_present(kind);              /* (iOS's service now, not at the first key: the software keyboard goes at once) */
	lp_say("usbhid: device %d (%04x:%04x, %s speed): a %s, reports of %d bytes from endpoint %#x\n", dev->address,
	    dev->descriptor->idVendor, dev->descriptor->idProduct,
	    dev->speed == LOW_SPEED ? "low" : dev->speed == FULL_SPEED ? "full" : dev->speed == HIGH_SPEED ? "high" : "super",
	    kind == KEYBOARD ? "keyboard" : "mouse", h->size, h->in->endpoint);
}
