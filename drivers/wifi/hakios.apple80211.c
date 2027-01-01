/* Based on xiongnemo/hakios-alioth a26de6c devices/redmi-k40/overlays/xnu/files/bsd/dev/hakios.apple80211.c. */
/*
 * Darwin-on-hakios: Apple80211, answered in the kernel.
 * Optional Wi-Fi reply defaults from xiongnemo/hakios-alioth (b0b440c).
 * Settings association and scan handling adapted from xiongnemo/hakios-alioth 3870751.
 * Link-up RSSI reporting adapted from xiongnemo/hakios-alioth ebe6078.
 *
 * Darwin's Wi-Fi side -- wifid, and through it Settings and the status bar -- talks to a Wi-Fi
 * driver in requests that were once ioctls and are, where the driver offers no user client,
 * ioctls still: SIOCGA80211 and SIOCSA80211 on any socket, with a struct apple80211req that
 * names the interface, a request type, a value, and a buffer in the caller's memory
 * (IO80211.framework: Apple80211Get/Set and their kin all end there). XNU hands an interface
 * ioctl it does not know to the interface, so they arrive in drivers/net/hakios.net.c, which
 * passes them here when its link is a radio.
 *
 * What is asked is answered from the station boundary (sys/hakios.sta.h): the radio's power,
 * its channels, a scan and what it heard, the network joined. What happens there by itself is
 * told to Darwin the way a driver tells it: kernel events of class 6 (IEEE 802.11), subclass 1,
 * whose code is Apple80211's own event number and whose data begins with the interface's name
 * in 16 bytes (IO80211.framework reads them from a PF_SYSTEM socket and compares the name).
 *
 * Every request is still written to the log -- who asks, get or set, the type, the value, the
 * length -- because which of them wifid needs is found that way. Never what a request carries:
 * a network's name or its key may be in there.
 *
 * The request types and the layouts are Apple's. The old ones are as the headers of its open
 * IO80211 sources once described them (apple80211_ioctl.h, apple80211_var.h); where Darwin userland 16.5
 * differs the layout was read out of IO80211.framework of 16.5, which fills and reads the same
 * structures on the other side (Apple80211GetWithIOCTL, _getScanData, _addScanResultToList,
 * _performAssociation, _dispatchAsyncAssocEvent, _dispatchLinkChangedEvent).
 *
 * A join: ASSOCIATE (20) carries the network's name, perhaps its access point, and the
 * passphrase as typed (the framework does not make the key of it), and is answered at once;
 * when the station has joined or failed, event 9 says so, and ASSOCIATE_RESULT (21) gives the
 * outcome as one of Apple80211's result numbers, which the framework turns into its errors:
 * 1 success, 21 "invalid PMK" (a wrong passphrase), 9 a timeout, 2 anything else.
 */
#include <kern/clock.h>
#include <kern/kalloc.h>
#include <kern/locks.h>
#include <kern/thread_call.h>
#include <libkern/libkern.h>
#include <pexpert/pexpert.h>
#include <sys/errno.h>
#include <sys/kauth.h>
#include <sys/kern_event.h>
#include <sys/kernel.h>
#include <sys/priv.h>
#include <sys/proc.h>
#include <sys/vnode.h>
#include <sys/vnode_internal.h>
#include <sys/hakios.input.h>
#include <sys/hakios.net.h>
#include <sys/hakios.sta.h>
#include <sys/sockio.h>
#include <sys/systm.h>

/* The live loader log, not only the kernel's message buffer, carries these. */
#define printf hakios_wifi_tell

#define SIOCSA80211             0x802869c8u     /* _IOW('i', 200, struct apple80211req) */
#define SIOCGA80211             0xc02869c9u     /* _IOWR('i', 201, struct apple80211req) */

struct apple80211req {
	char req_if_name[16];
	int32_t req_type;
	int32_t req_val;
	uint32_t req_len;
	user_addr_t req_data __attribute__((aligned(8)));
};

/* (as far as they have come by: the names help reading the log) */
static const char *
type_name(int32_t type)
{
	static const struct {
		int32_t type;
		const char *name;
	} names[] = {
		{ 1, "SSID" }, { 2, "AUTH_TYPE" }, { 3, "CIPHER_KEY" }, { 4, "CHANNEL" }, { 5, "POWERSAVE" }, { 6, "PROTMODE" },
		{ 7, "TXPOWER" }, { 8, "RATE" }, { 9, "BSSID" }, { 10, "SCAN_REQ" }, { 11, "SCAN_RESULT" }, { 12, "CARD_CAPABILITIES" },
		{ 13, "STATE" }, { 14, "PHY_MODE" }, { 15, "OP_MODE" }, { 16, "RSSI" }, { 17, "NOISE" }, { 18, "INT_MIT" }, { 19, "POWER" },
		{ 20, "ASSOCIATE" }, { 21, "ASSOCIATE_RESULT" }, { 22, "DISASSOCIATE" }, { 23, "STATUS_DEV_NAME" }, { 24, "IBSS_MODE" },
		{ 25, "HOST_AP_MODE" }, { 26, "AP_MODE" }, { 27, "SUPPORTED_CHANNELS" }, { 28, "LOCALE" }, { 29, "DEAUTH" },
		{ 30, "COUNTERMEASURES" }, { 32, "RATE_SET" }, { 42, "STATION_LIST" }, { 43, "DRIVER_VERSION" },
		{ 44, "HARDWARE_VERSION" }, { 46, "RSN_IE" }, { 47, "BACKGROUND_SCAN" }, { 48, "AP_IE_LIST" }, { 49, "STATS" },
		{ 50, "ASSOCIATION_STATUS" }, { 51, "COUNTRY_CODE" }, { 54, "RADIO_INFO" }, { 57, "MCS" }, { 66, "MCS_INDEX_SET" },
		{ 79, "STA_STATS" }, { 80, "ROAM_THRESH" }, { 83, "PMK_CACHE (eapolclient)" }, { 85, "IE" },
		{ 86, "SCAN_REQ_MULTIPLE" }, { 87, "BTCOEX_MODE" }, { 89, "PMK_CACHE_CLEAR (eapolclient)" }, { 90, "SCANCACHE_CLEAR" },
		{ 94, "VIRTUAL_IF_CREATE" }, { 95, "VIRTUAL_IF_DELETE" }, { 103, "CURRENT_NETWORK" }, { 106, "RSSI_BOUNDS" },
		{ 107, "ROAM" }, { 207, "CHANNELS_INFO" }, { 254, "HW_SUPPORTED_CHANNELS" }, { 383, "SET_PROPERTY" },
	};

	for (unsigned i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
		if (names[i].type == type) {
			return names[i].name;
		}
	}
	return "?";
}

/* ---- the layouts ------------------------------------------------------------------------------------------ */

#define CHANNEL_20MHZ           0x2u
#define CHANNEL_2GHZ            0x8u
#define CHANNEL_5GHZ            0x10u
#define CHANNEL_ACTIVE          0x80u           /* the radio may send there */
#define CHANNEL_DFS             0x100u

struct apple80211_channel {
	uint32_t version, channel, flags;
};

/* SUPPORTED_CHANNELS (27) and HW_SUPPORTED_CHANNELS (254): 4824 bytes */
struct apple80211_channels {
	uint32_t version, count;
	struct apple80211_channel channels[401];
	uint32_t unused;
};

/* CHANNELS_INFO (207): 10016 bytes; of each channel a byte in each of several rows, and a word of flags */
struct apple80211_channels_info {
	uint8_t unknown_0[12];
	uint16_t count;
	uint8_t unknown_1[800];
	uint8_t number[400], indoor[400], dfs[400], passive[400], wide_40[400], wide_80[400];
	uint8_t unknown_2[1602];
	uint32_t flags[400];
	uint8_t unknown_3[3600];
} __attribute__((packed));

/* SCAN_REQ (10): 5456 bytes */
struct apple80211_scan_request {
	uint32_t version, bss_type;
	uint8_t bssid[6], unused_0[2];
	uint32_t ssid_length;
	uint8_t ssid[32];
	uint32_t scan_type;                     /* 1: asking, 2: listening only */
	uint32_t phy_mode;
	uint16_t dwell_ms, unused_1;
	uint32_t rest_ms;
	uint32_t channel_count;
	struct apple80211_channel channels[400];
	uint64_t flags;
	uint32_t unused_2;
	uint32_t name_count;                    /* networks asked for by name, each in 56 bytes */
	uint8_t names[10][56];
	uint32_t short_ssid, unused_3;
};

/* SCAN_RESULT (11) and CURRENT_NETWORK (103): 1164 bytes */
struct apple80211_scan_result {
	uint32_t version;
	struct apple80211_channel channel;
	uint16_t noise_known;
	int16_t noise, snr, rssi;
	uint16_t beacon_interval, capability;
	uint8_t bssid[6];
	uint8_t rate_count, unused_0;
	uint32_t rates[15];                     /* Mbit/s */
	uint8_t ssid_length, ssid[32], unused_1[3];
	uint32_t age_ms;
	uint8_t flags, unused_2;
	uint16_t elements_length;               /* comes in as the room there is */
	uint8_t elements[1024];
};

/* ASSOCIATE (20): 592 bytes; of what follows the key (the RSN element wifid built, flags) nothing is used */
struct apple80211_assoc {
	uint32_t version;
	uint16_t mode, auth_lower, auth_upper, unused_0;
	uint32_t ssid_length;
	uint8_t ssid[32];
	uint8_t bssid[6], unused_1[2];
	uint32_t key_version, key_length, key_cipher;   /* cipher 10: a passphrase as typed; 6: the key (from 64 hex digits) */
	uint16_t key_flags, key_index;
	uint8_t key[64];
	uint8_t rest[0x250 - 0x88];
};

#define CIPHER_PMK              6
#define CIPHER_MSK_FOR          7               /* CIPHER_KEY: an 802.1X client's MSK, for the access point named in it */
#define CIPHER_MSK              9               /* ... for the one joined */
#define CIPHER_PASSPHRASE       10

/* CIPHER_KEY (3): 148 bytes, as eapolclient of 16.5 fills it */
struct apple80211_key {
	uint32_t version, length, cipher;
	uint16_t flags, index;
	uint8_t key[64];
	uint32_t rsc_length;
	uint8_t rsc[8];
	uint8_t bssid[6];
	uint8_t rest[0x94 - 0x62];
};

/* Apple80211's upper authentication types that eapolclient counts as 802.1X (wireless_is_wpa_enterprise()) */
static bool
enterprise(uint32_t upper)
{
	return upper == 0x1 || upper == 0x4 || upper == 0x80 || upper == 0x800 || upper == 0x4000 || upper == 0x8000;
}

/*
 * (2026-12-06, W8) Boot-arg wifi_wpa3_refuse=1 (default 0): a join that asks only for a kind of authentication the
 * station does not do is refused at once, said by name -- rather than handed to the station as WPA2 with a passphrase,
 * which scans, finds the network cannot be joined that way, gives back only "failed", and has left the network joined
 * before. 2 and 8 are WPA and WPA2 with a passphrase (apple80211_var.h); the two below were read out of IO80211 and
 * eapolclient of iOS 16.7 by the OnePlus Nord 2 port (upstream's note). Unlike upstream, 802.1X stays: this station does
 * it (eapolclient's key, set_key()). A request that also offers WPA2 with a passphrase (a WPA2/WPA3 network) joins as
 * WPA2, as before. With the option off, Munch retains its WPA3-SAE and PMF support.
 * from oosexgang/hakios-xnu-kernel common d02a3a4c: apple80211: a join asking for WPA3 (SAE), PSK-SHA256 or an
 * enterprise network alone is refused at once and said by name
 */
#define AUTH_UPPER_PASSPHRASE   (0x2u | 0x8u)

static const struct {
	uint16_t bits;
	const char *name, *why;
} auth_unbuilt[] = {
	{ 0x1000, "WPA3 Personal (SAE)", "the boot argument disables SAE-only joins" },
	{ 0x0400, "WPA2 with a passphrase and SHA-256 (PSK-SHA256)", "the station has no PSK-SHA256 handshake" },
};

/* Which of auth_unbuilt[] a join asks for when it asks for nothing the station does (-1: none, or WPA2 as well). */
static int
auth_refused(uint32_t upper)
{
	if ((upper & AUTH_UPPER_PASSPHRASE) != 0 || enterprise(upper)) {
		return -1;
	}
	for (unsigned i = 0; i < sizeof(auth_unbuilt) / sizeof(auth_unbuilt[0]); i++) {
		if (upper & auth_unbuilt[i].bits) {
			return (int)i;
		}
	}
	return -1;
}

/* the link event's data (at least 32 bytes, or the framework drops the event) */
struct apple80211_link_changed {
	uint8_t down, unused_0[3];
	int32_t rssi;
	uint16_t snr, noise;
	uint8_t unused_1[4];
	uint8_t involuntary, unused_2[3];
	uint32_t reason, subreason;
	uint8_t unused_3[4];
};

_Static_assert(sizeof(struct apple80211_assoc) == 592 && offsetof(struct apple80211_assoc, key) == 0x48,
    "the association request as Darwin userland 16.5 has it");
_Static_assert(sizeof(struct apple80211_key) == 0x94 && offsetof(struct apple80211_key, key) == 0x10 &&
    offsetof(struct apple80211_key, bssid) == 0x5c, "the iOS 16.5 802.1X key request layout");
_Static_assert(sizeof(struct apple80211_link_changed) == 32 && offsetof(struct apple80211_link_changed, reason) == 0x14,
    "the link event as Darwin userland 16.5 reads it");
_Static_assert(sizeof(struct apple80211_channels) == 4824, "the channel list as Darwin userland 16.5 has it");
_Static_assert(sizeof(struct apple80211_channels_info) == 10016 && offsetof(struct apple80211_channels_info, number) == 0x32e &&
    offsetof(struct apple80211_channels_info, flags) == 0x12d0, "the channels' description as Darwin userland 16.5 has it");
_Static_assert(sizeof(struct apple80211_scan_request) == 5456 && offsetof(struct apple80211_scan_request, channels) == 0x48 &&
    offsetof(struct apple80211_scan_request, flags) == 0x1308 && offsetof(struct apple80211_scan_request, names) == 0x1318,
    "the scan request as Darwin userland 16.5 has it");
_Static_assert(sizeof(struct apple80211_scan_result) == 1164 && offsetof(struct apple80211_scan_result, ssid_length) == 0x60 &&
    offsetof(struct apple80211_scan_result, age_ms) == 0x84 && offsetof(struct apple80211_scan_result, elements) == 0x8c,
    "a scan's result as Darwin userland 16.5 has it");

/* Apple80211's events (APPLE80211_M_...) */
enum { EVENT_POWER_CHANGED = 1, EVENT_SSID_CHANGED = 2, EVENT_BSSID_CHANGED = 3, EVENT_LINK_CHANGED = 4, EVENT_MODE_CHANGED = 8,
       EVENT_ASSOC_DONE = 9, EVENT_SCAN_DONE = 10, EVENT_STA_ARRIVE = 12, EVENT_STA_LEAVE = 13, EVENT_HOST_AP_STARTED = 30,
       EVENT_RSSI_CHANGED = 39, EVENT_RESET_INTERFACE = 49 };

/*
 * How well the network joined is heard, as a driver tells it from time to time: event 39,
 * APPLE80211_M_RSSI_CHANGED, the only way that number reaches the status bar. wifid (its event
 * callback's case 39) takes it from a dictionary of keys RSSI, SNR and NOISE, adds SCALED_RSSI and
 * hands it to its clients; IO80211.framework makes that dictionary out of what follows the
 * interface's name (at 0x1d30e1120 of 16.5's cache), which it wants to be 180 bytes at least. Fields
 * not marked known are left out of it, and what comes after the noise has marks of its own.
 */
struct apple80211_rssi_changed {
	uint8_t rssi_known, pad0[3];
	int32_t rssi;
	uint8_t per_core_known;
	int8_t per_core[2];
	uint8_t snr_known;
	int16_t snr;
	uint8_t noise_known, pad1;
	int16_t noise;
	uint8_t rest[0xb4 - 0x12];
} __attribute__((packed));
_Static_assert(sizeof(struct apple80211_rssi_changed) == 0xb4 && offsetof(struct apple80211_rssi_changed, rssi) == 4 &&
    offsetof(struct apple80211_rssi_changed, per_core_known) == 0x08 && offsetof(struct apple80211_rssi_changed, snr) == 0x0c &&
    offsetof(struct apple80211_rssi_changed, noise) == 0x10,
    "what IO80211.framework of 16.5 reads");

#define NOISE_FLOOR             (-95)           /* ath11k: ATH11K_DEFAULT_NOISE_FLOOR */
#define RSSI_EVERY_SECONDS      5

static const char interface_name[16] = "en0";   /* (drivers/net/hakios.net.c makes one interface, and that is its name) */
static const char ap_interface_name[16] = "ap1";

static LCK_GRP_DECLARE(apple80211_lock_group, "hakios-apple80211");
static LCK_MTX_DECLARE(apple80211_lock, &apple80211_lock_group);
static unsigned result_next;                    /* which of what the last scan heard a SCAN_RESULT request gets next */
static uint32_t join_result;                    /* of the last join asked for: 0 while it runs, then Apple80211's number */
static uint64_t join_intent;                    /* station's current request generation */
static bool join_pending;
static bool assoc_told;                         /* event 9 has been posted for the 802.1X join under way (on association) */
static uint8_t country[3];                      /* wifi_answers=1: the country code wifid set last (not told to the radio) */
static bool country_set;
static bool ap_active;                          /* SoftAP virtual interface ap1 state (ioctls 25/26/48/94/95) */
static int32_t host_ap_mode;
static int32_t ap_mode;
static uint8_t ap_ie_list[1024];
static uint32_t ap_ie_len;
static uint8_t ap_ssid[32];
static uint8_t ap_ssid_length;
static uint16_t ap_frequency = 2437;

/*
 * wifi_answers=1  Take wifid's optional requests on Munch by default; 0 refuses them.
 * Acknowledge SET_PROPERTY (383) and echo COUNTRY_CODE (51). The firmware keeps its own regulatory setting.
 */
static bool
answers(void)
{
	return hakios_wifi_option("wifi_answers") != 0;
}

/* ---- channels ---------------------------------------------------------------------------------------- */

static unsigned
channel_number(unsigned frequency)
{
	return frequency == 2484 ? 14 : frequency < 4000 ? (frequency - 2407) / 5 : (frequency - 5000) / 5;
}

static unsigned
channel_frequency(const struct apple80211_channel *channel)
{
	bool low = channel->flags & CHANNEL_2GHZ ? true : channel->flags & CHANNEL_5GHZ ? false : channel->channel <= 14;

	if (channel->channel == 0 || channel->channel > 196 || (channel->flags & 0x2000)) {     /* (0x2000: 6 GHz) */
		return 0;
	}
	return low ? (channel->channel == 14 ? 2484 : 2407 + 5 * channel->channel) : 5000 + 5 * channel->channel;
}

static void
channel_fill(struct apple80211_channel *channel, unsigned frequency, unsigned flags)
{
	channel->version = 1;
	channel->channel = channel_number(frequency);
	channel->flags = CHANNEL_20MHZ | (frequency < 4000 ? CHANNEL_2GHZ : CHANNEL_5GHZ) | (flags & HAKIOS_STA_CHANNEL_PASSIVE ?
	    0 : CHANNEL_ACTIVE) | (flags & HAKIOS_STA_CHANNEL_RADAR ? CHANNEL_DFS : 0);
}

/* ---- what the caller is given back ------------------------------------------------------------------- */

/* At most as many bytes as it has room for. */
static int
give(const struct apple80211req *request, const void *data, size_t length)
{
	return request->req_data == USER_ADDR_NULL ? 0 : copyout(data, request->req_data, length < request->req_len ? length :
	       request->req_len);
}

/* An access point in the form a scan's result has; the caller has said how much room for elements there is. */
static int
give_network(const struct apple80211req *request, const struct hakios_sta_bss *bss)
{
	struct apple80211_scan_result *result = kalloc_data(sizeof(*result), Z_WAITOK | Z_ZERO);
	unsigned room = sizeof(result->elements);
	int error;

	if (result == NULL) {
		return ENOMEM;
	}
	if (request->req_len >= sizeof(*result) && copyin(request->req_data, result, offsetof(struct apple80211_scan_result,
	    elements)) == 0 && result->elements_length < room) {
		room = result->elements_length;
	}
	bzero(result, sizeof(*result));
	result->version = 1;
	channel_fill(&result->channel, bss->frequency, 0);
	result->rssi = bss->rssi;
	result->beacon_interval = bss->beacon_interval;
	result->capability = bss->capability;
	memcpy(result->bssid, bss->bssid, sizeof(result->bssid));
	result->ssid_length = bss->ssid_length;
	memcpy(result->ssid, bss->ssid, bss->ssid_length);
	result->age_ms = bss->age_ms;
	result->elements_length = (uint16_t)(bss->elements_length <= room ? bss->elements_length : 0);
	memcpy(result->elements, bss->elements, result->elements_length);
	/* the rates it says it has (elements 1 and 50: units of 500 kbit/s, the top bit marks the ones everybody must have) */
	for (unsigned at = 0; at + 2 <= bss->elements_length && at + 2 + bss->elements[at + 1] <= bss->elements_length;
	    at += 2 + bss->elements[at + 1]) {
		for (unsigned i = 0; (bss->elements[at] == 1 || bss->elements[at] == 50) && i < bss->elements[at + 1]; i++) {
			unsigned rate = (bss->elements[at + 2 + i] & 0x7f) / 2;

			if (rate != 0 && rate <= 54 && result->rate_count < 15) {
				result->rates[result->rate_count++] = rate;
			}
		}
	}
	error = give(request, result, sizeof(*result));
	kfree_data(result, sizeof(*result));
	return error;
}

/* ---- the access point's configuration, from /var/run/hostapd.conf --------------------------------------- */

static uint8_t
hex_nibble(uint8_t c)
{
	return c >= '0' && c <= '9' ? (uint8_t)(c - '0') : c >= 'a' && c <= 'f' ? (uint8_t)(c - 'a' + 10) :
	    c >= 'A' && c <= 'F' ? (uint8_t)(c - 'A' + 10) : 0xff;
}

/* Read /var/run/hostapd.conf into `what` (`path` is filled for errors). True when there is a usable configuration to ask for. */
static bool
ap_read_config(struct hakios_sta_ap *what, const uint8_t *ssid, uint8_t ssid_length, uint16_t frequency, char *path)
{
	vfs_context_t context = vfs_context_kernel();
	vnode_t vnode = NULLVP;
	struct vnode_attr attributes;
	uint8_t *data = NULL;
	char *line, *end;
	char hw_mode = 'g';
	unsigned channel_number = 0;
	int left = 0;

	memset_s(what, sizeof(*what), 0, sizeof(*what));
	if (ssid != NULL && ssid_length != 0 && ssid_length <= sizeof(what->ssid)) {
		memcpy(what->ssid, ssid, ssid_length);
		what->ssid_length = ssid_length;
	}
	what->frequency = frequency != 0 ? frequency : 2437;
	if (rootvnode == NULLVP) {
		printf("apple80211: %s: no root vnode\n", path);
	} else if (vnode_lookup(path, 0, &vnode, context) != 0) {
		printf("apple80211: %s: vnode_lookup failed\n", path);
	} else {
		VATTR_INIT(&attributes);
		VATTR_WANTED(&attributes, va_data_size);
		if (vnode_getattr(vnode, &attributes, context) != 0) {
			printf("apple80211: %s: vnode_getattr failed\n", path);
		} else if (attributes.va_data_size == 0 || attributes.va_data_size > 16384) {
			printf("apple80211: %s: size %llu unusable\n", path, (unsigned long long)attributes.va_data_size);
		} else if ((data = kalloc_data(attributes.va_data_size + 1, Z_WAITOK)) == NULL) {
			printf("apple80211: %s: no memory for %llu bytes\n", path, (unsigned long long)attributes.va_data_size);
		} else {
			int error = vn_rdwr(UIO_READ, vnode, (caddr_t)data, (int)attributes.va_data_size, 0, UIO_SYSSPACE, 0,
			    vfs_context_ucred(context), &left, vfs_context_proc(context));

			data[attributes.va_data_size] = 0;
			if (error != 0 || left != 0) {
				printf("apple80211: %s: read failed error %d left %d\n", path, error, left);
			} else {
				line = (char *)data;
				end = line + attributes.va_data_size;
				while (line < end) {
					char *newline = memchr(line, '\n', (size_t)(end - line));
					char *line_end = newline != NULL ? newline : end;
					char *equals = memchr(line, '=', (size_t)(line_end - line));

					if (line[0] != '#' && equals != NULL) {
						char *value = equals + 1;
						size_t key_length = (size_t)(equals - line), value_length = (size_t)(line_end - value);

						while (value_length != 0 && value[value_length - 1] == '\r') {
							value_length--;
						}
						if (key_length == 4 && memcmp(line, "ssid", 4) == 0 && value_length > 0 &&
						    value_length <= sizeof(what->ssid)) {
							memcpy(what->ssid, value, value_length);
							what->ssid_length = (uint8_t)value_length;
						} else if (key_length == 14 && memcmp(line, "wpa_passphrase", 14) == 0 &&
						    value_length >= 8 && value_length <= 63) {
							memcpy(what->passphrase, value, value_length);
							what->passphrase_length = (uint8_t)value_length;
							what->pmk_set = false;
						} else if (key_length == 7 && memcmp(line, "wpa_psk", 7) == 0 && value_length == 64) {
							bool good = true;
							uint8_t psk[32];

							for (unsigned i = 0; i < 32; i++) {
								uint8_t high = hex_nibble((uint8_t)value[2 * i]);
								uint8_t low = hex_nibble((uint8_t)value[2 * i + 1]);

								good &= high != 0xff && low != 0xff;
								psk[i] = (uint8_t)(high << 4 | low);
							}
							if (good) {
								memcpy(what->pmk, psk, sizeof(psk));
								what->pmk_set = true;
								what->passphrase_length = 0;
							}
							memset_s(psk, sizeof(psk), 0, sizeof(psk));
						} else if (key_length == 7 && memcmp(line, "channel", 7) == 0) {
							channel_number = 0;
							for (size_t i = 0; i < value_length && value[i] >= '0' && value[i] <= '9'; i++) {
								channel_number = channel_number * 10 + (unsigned)(value[i] - '0');
							}
						} else if (key_length == 7 && memcmp(line, "hw_mode", 7) == 0 && value_length >= 1) {
							hw_mode = value[0];
						}
					}
					line = newline != NULL ? newline + 1 : end;
				}
			}
		}
		if (data != NULL) {
			kfree_data(data, attributes.va_data_size + 1);
		}
		vnode_put(vnode);
	}
	if (channel_number != 0) {
		if (channel_number >= 2412 && channel_number <= 5925) {
			what->frequency = (uint16_t)channel_number;
		} else if (channel_number == 14) {
			what->frequency = 2484;
		} else if (channel_number <= 14 && hw_mode != 'a') {
			what->frequency = (uint16_t)(2407 + 5 * channel_number);
		} else if (channel_number >= 1 && channel_number <= 196) {
			what->frequency = (uint16_t)(5000 + 5 * channel_number);
		}
	}
	printf("apple80211: %s: ssid %u bytes, channel %u MHz, hw_mode %c, passphrase %u%s%s\n", path,
	    what->ssid_length, what->frequency, hw_mode, what->passphrase_length,
	    what->pmk_set ? " (PSK)" : "", what->ssid_length != 0 ? "" : " (incomplete)");
	return (what->ssid_length != 0);
}

/* Keep the name/channel the configuration named, so hostapd's own SSID query gets it. */
static void
ap_store_config(const struct hakios_sta_ap *what)
{
	if (what->ssid_length == 0 || what->ssid_length > sizeof(ap_ssid)) {
		return;
	}
	lck_mtx_lock(&apple80211_lock);
	memcpy(ap_ssid, what->ssid, what->ssid_length);
	ap_ssid_length = what->ssid_length;
	ap_frequency = what->frequency;
	lck_mtx_unlock(&apple80211_lock);
}

/*
 * What wifid wrote for hostapd: interface=, ssid=, wpa_passphrase= (or wpa_psk=), channel=. The kernel's access point
 * takes them from here; hostapd's own Apple80211 requests only trigger the start (and are otherwise accepted quietly).
 * 0 if there is no complete configuration yet, else 0/errno from asking the station side to start it.
 */
static int
ap_configure(const uint8_t *ssid, uint8_t ssid_length, uint16_t frequency)
{
	char path[] = "/var/run/hostapd.conf";
	struct hakios_sta_ap what;
	int error;

	if (!ap_read_config(&what, ssid, ssid_length, frequency, path)) {
		printf("apple80211: %s: no usable access point configuration\n", path);
		memset_s(&what, sizeof(what), 0, sizeof(what));
		return 0;
	}
	ap_store_config(&what);
	printf("apple80211: %s: name %u bytes, channel %u MHz, key %s\n", path, what.ssid_length, what.frequency,
	    what.pmk_set ? "PSK" : what.passphrase_length >= 8 ? "passphrase" : "none");
	if (!what.pmk_set && what.passphrase_length < 8) {
		printf("apple80211: access point config has a name (%u bytes) but no passphrase: not started\n", what.ssid_length);
		memset_s(&what, sizeof(what), 0, sizeof(what));
		return 0;
	}
	printf("apple80211: starting the access point from %s: channel %u MHz, WPA2 %s\n", path,
	    what.frequency, what.pmk_set ? "PSK" : "passphrase");
	error = hakios_sta_ask_ap(&what);
	memset_s(&what, sizeof(what), 0, sizeof(what));
	return error;
}

/* ---- get ---------------------------------------------------------------------------------------------- */

static int
get(struct apple80211req *request)
{
	struct hakios_sta_state *state;
	bool is_ap = memcmp(request->req_if_name, ap_interface_name, sizeof("ap1")) == 0;
	int error = 0;

	switch (request->req_type) {
	case 43:
	case 44: {                              /* the driver's and the hardware's name: the text alone, in 256 bytes */
		static const char name[256] = "hakios: ath11k for the WCN6750";

		return give(request, name, sizeof(name));
	}
	case 12: {
		/*
		 * What the card can do, a bit each (apple80211_var.h: APPLE80211_CAP_*): the 13 bytes are the
		 * bits alone, from the first (the framework hands in a buffer that begins after the old
		 * header's version word). TKIP with Michael MIC, AES, AES-CCM, HostAP (7, which wifid tests
		 * before it will touch the MIS dynamic store), power management, short slot and preamble,
		 * WPA2, WME, short guard interval at 20 MHz. Read wrong, the framework sees no WPA2 and
		 * builds no join for a WPA2 network ("Unable to join").
		 */
		uint8_t bits[13] = { 0 };
		static const uint8_t has[] = { 1, 2, 3, 6, 7, 9, 10, 12, 14, 17, 19 };

		for (unsigned i = 0; i < sizeof(has); i++) {
			bits[has[i] / 8] |= (uint8_t)(1u << (has[i] % 8));
		}
		/* PMF and SAE capability bits (dekefake/hackios-op8pro 37f3812). */
		if (hakios_wifi_option("wifi_sae") == 1) {
			bits[52 / 8] |= 1u << (52 % 8);
			bits[75 / 8] |= 1u << (75 % 8);
		}
		return give(request, bits, sizeof(bits));
	}
	case 19: {                              /* the radio's power: one radio. Until the driver is up it counts as on: it */
		struct {                        /* is being brought up, and Darwin asks this once, early */
			uint32_t version, radios, state[4];
		} answer = { .version = 1, .radios = 1, .state = { !hakios_sta_present() || hakios_sta_powered() } };

		return give(request, &answer, sizeof(answer));
	}
	case 15:                                /* the mode: STA (1) on en0, HOSTAP (8) on ap1 or while the hotspot runs */
		request->req_val = (is_ap || hakios_sta_ap_running()) ? 8 : 1;
		return 0;
	case 25:                                /* HOST_AP_MODE */
		lck_mtx_lock(&apple80211_lock);
		request->req_val = host_ap_mode;
		lck_mtx_unlock(&apple80211_lock);
		return 0;
	case 26:                                /* AP_MODE */
		lck_mtx_lock(&apple80211_lock);
		request->req_val = ap_mode;
		lck_mtx_unlock(&apple80211_lock);
		return 0;
	case 48: {                              /* AP_IE_LIST */
		uint32_t len;
		uint8_t *copy;

		lck_mtx_lock(&apple80211_lock);
		len = ap_ie_len;
		if (len == 0) {
			lck_mtx_unlock(&apple80211_lock);
			request->req_len = 0;
			return 0;
		}
		lck_mtx_unlock(&apple80211_lock);
		if ((copy = kalloc_data(sizeof(ap_ie_list), Z_WAITOK | Z_ZERO)) == NULL) {
			return ENOMEM;
		}
		lck_mtx_lock(&apple80211_lock);
		len = ap_ie_len;
		memcpy(copy, ap_ie_list, len);
		lck_mtx_unlock(&apple80211_lock);
		error = give(request, copy, len);
		if (error == 0) {
			request->req_len = len;
		}
		kfree_data(copy, sizeof(ap_ie_list));
		return error;
	}
	case 106: {
		/*
		 * (2026-12-06, W8) Boot-arg wifi_rssi_bounds=1 (default 0: refused, as before): the bounds wifid's auto-join
		 * weighs a known network's strength by (RSSI_BOUNDS, asked once as wifid starts -- "get 106 (RSSI_BOUNDS) 1
		 * times, answered 0 times" in this port's runs): version 1, the least and the most RSSI it counts with (its own
		 * defaults, -19 and 65, unchanged), and the threshold in dBm. Upstream found wifid then keeps a threshold of 7,
		 * above every network ever heard, and turns each known network down ("Below minimum RSSI threshold"): only a
		 * tap joins one. wifi_rssi_threshold=DBM: the weakest network auto-join takes, -127 to -1 (default -80). The
		 * layout is upstream's (found by the OnePlus Nord 2 port of iOS, frxncyyy/ios-denniz); 16.5's is not checked.
		 * from oosexgang/hakios-xnu-kernel common 876a7887: apple80211: RSSI_BOUNDS answered, so that auto-join takes
		 * known networks
		 */
		uint32_t on = 0;
		struct {
			uint32_t version;
			int32_t least, most, threshold;
		} answer = { .version = 1, .least = -19, .most = 65, .threshold = -80 };
		int32_t threshold = 0;

		if (!PE_parse_boot_argn("wifi_rssi_bounds", &on, sizeof(on)) || on == 0) {
			return EOPNOTSUPP;
		}
		if (PE_parse_boot_argn("wifi_rssi_threshold", &threshold, sizeof(threshold)) && threshold >= -127 &&
		    threshold <= -1) {
			answer.threshold = threshold;
		}
		return give(request, &answer, sizeof(answer));
	}
	case 27:
	case 254: {                             /* the channels the radio may tune to */
		struct apple80211_channels *answer;
		struct hakios_sta_channel channels[96];
		unsigned count = hakios_sta_channels(channels, 96);

		if (count == 0 || (answer = kalloc_data(sizeof(*answer), Z_WAITOK | Z_ZERO)) == NULL) {
			return count == 0 ? ENXIO : ENOMEM;
		}
		answer->version = 1;
		answer->count = count;
		for (unsigned i = 0; i < count; i++) {
			channel_fill(&answer->channels[i], channels[i].frequency, channels[i].flags);
		}
		error = give(request, answer, sizeof(*answer));
		kfree_data(answer, sizeof(*answer));
		return error;
	}
	case 207: {                             /* ... and more of each */
		struct apple80211_channels_info *answer;
		struct hakios_sta_channel channels[96];
		unsigned count = hakios_sta_channels(channels, 96);

		if (count == 0 || (answer = kalloc_data(sizeof(*answer), Z_WAITOK | Z_ZERO)) == NULL) {
			return count == 0 ? ENXIO : ENOMEM;
		}
		answer->count = (uint16_t)count;
		for (unsigned i = 0; i < count; i++) {
			struct apple80211_channel channel;

			channel_fill(&channel, channels[i].frequency, channels[i].flags);
			answer->number[i] = (uint8_t)channel.channel;
			answer->dfs[i] = (channels[i].flags & HAKIOS_STA_CHANNEL_RADAR) != 0;
			answer->passive[i] = (channels[i].flags & HAKIOS_STA_CHANNEL_PASSIVE) != 0;
			answer->flags[i] = channel.flags;
		}
		error = give(request, answer, sizeof(*answer));
		kfree_data(answer, sizeof(*answer));
		return error;
	}
	case 21:                                /* how the last join went (0: not over yet) */
		lck_mtx_lock(&apple80211_lock);
		request->req_val = (int32_t)join_result;
		lck_mtx_unlock(&apple80211_lock);
		return 0;
	case 51: {                              /* wifi_answers=1: the country code as set (the 3 bytes alone); none yet: */
		uint8_t code[3];                /* refused as before */
		bool have;

		if (!answers()) {
			return EOPNOTSUPP;
		}
		lck_mtx_lock(&apple80211_lock);
		have = country_set;
		memcpy(code, country, sizeof(code));
		lck_mtx_unlock(&apple80211_lock);
		return have ? give(request, code, sizeof(code)) : EOPNOTSUPP;
	}
	case 11: {                              /* what the last scan heard, one access point a request; EIO: that was all */
		struct hakios_sta_bss *bss = kalloc_data(sizeof(*bss), Z_WAITOK);
		bool there;

		if (bss == NULL) {
			return ENOMEM;
		}
		if (hakios_sta_settings()) {
			there = hakios_sta_heard_next(bss);
		} else {
			unsigned index;

			lck_mtx_lock(&apple80211_lock);
			index = result_next++;
			lck_mtx_unlock(&apple80211_lock);
			there = hakios_sta_heard(index, bss);
		}
		error = there ? give_network(request, bss) : EIO;
		kfree_data(bss, sizeof(*bss));
		return error;
	}
	case 42: {                              /* STATION_LIST: the hotspot's stations, for wifid */
		uint8_t macs[8][6];
		uint8_t *answer;
		unsigned count, most;

		if (request->req_len < 8 || request->req_data == USER_ADDR_NULL || request->req_len > 8192) {
			return EINVAL;
		}
		count = hakios_sta_stations(macs, 8);
		if ((answer = kalloc_data(request->req_len, Z_WAITOK | Z_ZERO)) == NULL) {
			return ENOMEM;
		}
		*(uint32_t *)(answer + 0) = 1;
		most = (unsigned)((request->req_len - 8) / 16);
		if (count > most) {
			count = most;
		}
		*(uint32_t *)(answer + 4) = count;
		for (unsigned i = 0; i < count; i++) {
			uint8_t *entry = answer + 8 + i * 16;

			*(uint32_t *)(entry + 0) = 1;
			memcpy(entry + 4, macs[i], 6);
			*(int32_t *)(entry + 12) = -40;
		}
		error = give(request, answer, request->req_len);
		kfree_data(answer, request->req_len);
		printf("apple80211: %s STATION_LIST: %u stations\n", request->req_if_name, count);
		return error;
	}
	default:
		break;
	}

	if (is_ap) {
		if (request->req_type == 1) {
			uint8_t answer[33];
			uint8_t length;

			memset(answer, 0, sizeof(answer));
			lck_mtx_lock(&apple80211_lock);
			length = ap_ssid_length;
			memcpy(answer, ap_ssid, length);
			lck_mtx_unlock(&apple80211_lock);
			if (length == 0) {
				char path[] = "/var/run/hostapd.conf";
				struct hakios_sta_ap what;

				if (ap_read_config(&what, NULL, 0, 2437, path)) {
					ap_store_config(&what);
					lck_mtx_lock(&apple80211_lock);
					length = ap_ssid_length;
					memcpy(answer, ap_ssid, length);
					lck_mtx_unlock(&apple80211_lock);
				}
				memset_s(&what, sizeof(what), 0, sizeof(what));
			}
			/* hostapd's get_ssid wants the returned req_len below 33: the SSID's own length, not the buffer. */
			printf("apple80211: ap1 get SSID: %u bytes\n", length);
			request->req_len = length;
			return give(request, answer, length);
		}
		if (request->req_type == 13) {
			lck_mtx_lock(&apple80211_lock);
			request->req_val = ap_active ? 4 : 0;
			lck_mtx_unlock(&apple80211_lock);
			return 0;
		}
		if (request->req_type == 73 || request->req_type == 78) {
			size_t size = request->req_type == 73 ? 0x410 : 0x94;
			uint8_t *answer;
			int error;

			if (request->req_len < size) {
				return EINVAL;
			}
			if ((answer = kalloc_data(size, Z_WAITOK | Z_ZERO)) == NULL) {
				return ENOMEM;
			}
			*(uint32_t *)answer = 1;
			error = give(request, answer, size);
			kfree_data(answer, size);
			return error;
		}
		return EOPNOTSUPP;
	}

	/*
	 * The rest is about the network joined, and there is none unless the station says so -- or one being joined that
	 * the station is associated with while an 802.1X client authenticates (eapolclient asks BSSID, SSID and AUTH_TYPE
	 * then, and without the BSSID it takes the link to be down and sends nothing).
	 */
	if ((state = kalloc_data(sizeof(*state), Z_WAITOK)) == NULL) {
		return ENOMEM;
	}
	hakios_sta_state(state);
	bool there = state->phase == HAKIOS_STA_JOINED || state->authenticating;
	switch (request->req_type) {
	case 13:                                /* the state: APPLE80211_S_INIT 0, _SCAN 1, _AUTH 2, _ASSOC 3, _RUN 4 */
		request->req_val = state->phase == HAKIOS_STA_JOINED ? 4 : state->authenticating ? 3 : state->phase ==
		    HAKIOS_STA_JOINING ? 2 : state->phase == HAKIOS_STA_SCANNING ? 1 : 0;
		break;
	case 1:                                 /* its name; the length goes back in the request */
		if (!there) {
			error = ENXIO;
		} else if ((error = give(request, state->bss.ssid, state->bss.ssid_length)) == 0) {
			request->req_len = state->bss.ssid_length;
		}
		break;
	case 9:                                 /* its access point's address */
		error = !there ? ENXIO : give(request, state->bss.bssid, 6);
		break;
	case 4: {                               /* its channel */
		struct {
			uint32_t version;
			struct apple80211_channel channel;
		} answer = { .version = 1 };

		if (!there) {
			error = ENXIO;
		} else {
			channel_fill(&answer.channel, state->bss.frequency, 0);
			error = give(request, &answer, sizeof(answer));
		}
		break;
	}
	case 16: {                              /* how strongly it is heard: dBm, per radio and all together, twice over */
		struct {
			uint32_t version, radios, unit;
			int32_t each[4], all, each_ext[4], all_ext;
		} answer = { .version = 1, .radios = 1, .each = { state->bss.rssi }, .all = state->bss.rssi,
			     .each_ext = { state->bss.rssi }, .all_ext = state->bss.rssi };

		error = state->phase != HAKIOS_STA_JOINED ? ENXIO : give(request, &answer, sizeof(answer));
		break;
	}
	case 17: {                              /* what it is heard over: laid out as the RSSI above */
		struct {
			uint32_t version, radios, unit;
			int32_t each[4], all, each_ext[4], all_ext;
		} answer = { .version = 1, .radios = 1, .each = { NOISE_FLOOR }, .all = NOISE_FLOOR, .each_ext = { NOISE_FLOOR },
			     .all_ext = NOISE_FLOOR };

		error = state->phase != HAKIOS_STA_JOINED ? ENXIO : give(request, &answer, sizeof(answer));
		break;
	}
	case 103:                               /* all of it, as a scan's result */
		error = !there ? ENXIO : give_network(request, &state->bss);
		break;
	case 2: {                               /* how it was joined: open system, then WPA2 with a passphrase */
		struct {
			uint32_t version, lower, upper, extended;
		} answer = { .version = 1, .lower = 1, .upper = (enterprise(state->auth_upper) ||
		    state->auth_upper == HAKIOS_STA_AUTH_SAE) ? state->auth_upper :
		    state->bss.capability & 0x10 ? 8 : 0 };

		error = !there ? ENXIO : give(request, &answer, sizeof(answer));
		break;
	}
	default:
		error = EOPNOTSUPP;
		break;
	}
	kfree_data(state, sizeof(*state));
	return error;
}

/* ---- set ---------------------------------------------------------------------------------------------- */

static int
set_scan(const struct apple80211req *request, char *said, size_t said_size)
{
	struct apple80211_scan_request *asked;
	struct hakios_sta_scan *what;
	unsigned unknown = 0;
	int error;

	if (request->req_len != sizeof(*asked)) {
		return EINVAL;
	}
	if (!hakios_sta_present()) {
		return EBUSY;                   /* (the radio is still being brought up: the framework tries again) */
	}
	asked = kalloc_data(sizeof(*asked), Z_WAITOK);
	what = kalloc_data(sizeof(*what), Z_WAITOK | Z_ZERO);
	if (asked == NULL || what == NULL || (error = copyin(request->req_data, asked, sizeof(*asked))) != 0) {
		error = asked == NULL || what == NULL ? ENOMEM : error;
		goto out;
	}
	bool settings = hakios_sta_settings();

	if (settings && (asked->ssid_length > sizeof(what->ssid) || asked->channel_count > 400 || asked->name_count > 10)) {
		error = EINVAL;
		goto out;
	}
	if (asked->ssid_length <= sizeof(what->ssid)) {
		what->ssid_length = (uint8_t)asked->ssid_length;
		memcpy(what->ssid, asked->ssid, asked->ssid_length);
	}
	what->passive = asked->scan_type == 2;
	what->dwell_ms = asked->dwell_ms;
	/* (more channels than there is room to name: every channel) */
	for (unsigned i = 0; i < asked->channel_count && i < 400 && asked->channel_count <= 64; i++) {
		unsigned frequency = channel_frequency(&asked->channels[i]);

		if (frequency != 0) {
			what->frequencies[what->frequency_count++] = (uint16_t)frequency;
		} else {
			unknown++;
		}
	}
	snprintf(said, said_size, " (a scan: type %u, %u channels of which %u are not the radio's, %u ms on each, a name of %u bytes, "
	    "%u more names, flags %#llx)", asked->scan_type, asked->channel_count, unknown, asked->dwell_ms, asked->ssid_length,
	    asked->name_count, asked->flags);
	if (asked->channel_count != 0 && asked->channel_count <= 64 && what->frequency_count == 0) {
		error = EINVAL;                 /* (nothing of what is asked for is a channel of this radio's) */
	} else {
		if (!settings) {
			lck_mtx_lock(&apple80211_lock);
			result_next = 0;
			lck_mtx_unlock(&apple80211_lock);
		}
		error = hakios_sta_ask_scan(what);
	}
out:
	if (asked != NULL) {
		kfree_data(asked, sizeof(*asked));
	}
	if (what != NULL) {
		kfree_data(what, sizeof(*what));
	}
	return error;
}

static int
set_join(const struct apple80211req *request, char *said, size_t said_size)
{
	struct apple80211_assoc *asked;
	struct hakios_sta_join *what;
	int error;

	if (request->req_len < offsetof(struct apple80211_assoc, rest)) {
		return EINVAL;
	}
	asked = kalloc_data(sizeof(*asked), Z_WAITOK | Z_ZERO);
	what = kalloc_data(sizeof(*what), Z_WAITOK | Z_ZERO);
	if (asked == NULL || what == NULL || (error = copyin(request->req_data, asked, offsetof(struct apple80211_assoc, rest))) != 0) {
		error = asked == NULL || what == NULL ? ENOMEM : error;
		goto out;
	}
	/* (lengths and kinds only: the name, the access point and the key stay out of the log) */
	snprintf(said, said_size, " (a join: a name of %u bytes, %s access point, authentication %#x/%#x, a key of %u bytes of kind %u)",
	    asked->ssid_length, asked->bssid[0] | asked->bssid[1] | asked->bssid[2] | asked->bssid[3] | asked->bssid[4] |
	    asked->bssid[5] ? "a given" : "any", asked->auth_lower, asked->auth_upper, asked->key_length, asked->key_cipher);
	printf("apple80211: join request: SSID length %u, authentication %#x/%#x, key cipher %u, key length %u\n",
	    asked->ssid_length, asked->auth_lower, asked->auth_upper, asked->key_cipher, asked->key_length);
	{
		static int refuse = -1;         /* wifi_wpa3_refuse (see auth_refused()) */
		int refused;

		if (refuse < 0) {
			uint32_t on = 0;

			PE_parse_boot_argn("wifi_wpa3_refuse", &on, sizeof(on));
			refuse = on != 0;
		}
		if (refuse && (refused = auth_refused(asked->auth_upper)) >= 0) {
			printf("apple80211: A JOIN OF %s IS REFUSED (authentication %#x, wifi_wpa3_refuse=1): %s\n",
			    auth_unbuilt[refused].name, asked->auth_upper, auth_unbuilt[refused].why);
			strlcat(said, " (refused by name: wifi_wpa3_refuse=1)", said_size);
			error = EINVAL;
			goto out;
		}
	}
	if (asked->ssid_length == 0 || asked->ssid_length > sizeof(what->ssid)) {
		error = EINVAL;
		goto out;
	}
	what->ssid_length = (uint8_t)asked->ssid_length;
	memcpy(what->ssid, asked->ssid, asked->ssid_length);
	memcpy(what->bssid, asked->bssid, sizeof(what->bssid));
	what->auth_upper = asked->auth_upper;
	if (what->auth_upper == HAKIOS_STA_AUTH_SAE &&
	    (hakios_wifi_option("wifi_sae") != 1 || asked->key_cipher != CIPHER_PASSPHRASE ||
	    asked->key_length < 8 || asked->key_length > 63)) {
		error = EOPNOTSUPP;
		goto out;
	}
	if (asked->key_length == 0 && enterprise(asked->auth_upper)) {
		what->security = HAKIOS_STA_WPA2_8021X;         /* (the key comes later, from eapolclient: set_key()) */
		strlcat(said, " (802.1X)", said_size);
	} else if (asked->key_length == 0 && (asked->auth_upper == 0 || !hakios_sta_settings())) {
		what->security = HAKIOS_STA_OPEN;
	} else if (asked->key_cipher == CIPHER_PASSPHRASE && asked->key_length >= 8 && asked->key_length <= 63) {
		what->security = HAKIOS_STA_WPA2_PSK;
		what->passphrase_length = (uint8_t)asked->key_length;
		memcpy(what->passphrase, asked->key, asked->key_length);
	} else if (asked->key_cipher == CIPHER_PMK && asked->key_length == sizeof(what->pmk)) {
		what->security = HAKIOS_STA_WPA2_PSK;
		memcpy(what->pmk, asked->key, sizeof(what->pmk));
	} else {
		error = EINVAL;
		goto out;
	}
	if (!hakios_sta_settings()) {
		lck_mtx_lock(&apple80211_lock);
		join_result = 0;
		lck_mtx_unlock(&apple80211_lock);
	}
	error = hakios_sta_ask_join(what);
out:
	if (asked != NULL) {
		memset_s(asked, sizeof(*asked), 0, sizeof(*asked));
		kfree_data(asked, sizeof(*asked));
	}
	if (what != NULL) {
		memset_s(what, sizeof(*what), 0, sizeof(*what));
		kfree_data(what, sizeof(*what));
	}
	return error;
}

/* CIPHER_KEY: an 802.1X client's key for the join under way (lengths and kinds only in the log, never the key) */
static int
set_key(const struct apple80211req *request, char *said, size_t said_size)
{
	struct apple80211_key *asked;
	int error = priv_check_cred(kauth_cred_get(), PRIV_NET_INTERFACE_CONTROL, 0);

	if (error != 0) {
		return error;
	}
	if (request->req_len < offsetof(struct apple80211_key, rest)) {
		return EINVAL;
	}
	if ((asked = kalloc_data(sizeof(*asked), Z_WAITOK | Z_ZERO)) == NULL) {
		return ENOMEM;
	}
	if ((error = copyin(request->req_data, asked, offsetof(struct apple80211_key, rest))) != 0) {
		goto out;
	}
	snprintf(said, said_size, " (a key: cipher %u, %u bytes, %s)", asked->cipher, asked->length, asked->cipher ==
	    CIPHER_MSK_FOR ? "an 802.1X MSK for a given access point" : asked->cipher == CIPHER_MSK ? "an 802.1X MSK" :
	    asked->cipher == CIPHER_PMK ? "a PMK" : "of a kind not taken here");
	if (asked->cipher != CIPHER_MSK_FOR && asked->cipher != CIPHER_MSK && asked->cipher != CIPHER_PMK) {
		error = EOPNOTSUPP;                     /* (WEP's: 1, 2) */
	} else if (asked->length == 0) {
		error = 0;                              /* (taken back: nothing is kept past the join anyway) */
	} else if (asked->length > sizeof(asked->key) || asked->length < 32) {
		error = EINVAL;
	} else {
		error = hakios_sta_session_key(asked->key, asked->length, asked->cipher == CIPHER_MSK_FOR ? asked->bssid : NULL);
		printf("apple80211: the 802.1X client's key (%u bytes) for the join: %d%s\n", asked->length, error, error == ENXIO ?
		    " (no join of an 802.1X network waits for one)" : "");
	}
out:
	memset_s(asked, sizeof(*asked), 0, sizeof(*asked));
	kfree_data(asked, sizeof(*asked));
	return error;
}

static int
set(const struct apple80211req *request, char *said, size_t said_size)
{
	bool is_ap = memcmp(request->req_if_name, ap_interface_name, sizeof("ap1")) == 0;

	if (is_ap) {
		switch (request->req_type) {
		case 1: {                               /* SSID */
			uint8_t name[32];
			size_t length;

			if (request->req_len >= 1 && request->req_len <= sizeof(name)) {
				length = request->req_len;
				if (copyin(request->req_data, name, length) != 0) {
					return EFAULT;
				}
			} else {
				char text[33];
				size_t copied = 0;

				if (copyinstr(request->req_data, text, sizeof(text), &copied) == 0 && copied > 1) {
					length = copied - 1;
					if (length > sizeof(name)) {
						length = sizeof(name);
					}
					memcpy(name, text, length);
				} else {
					if (copyin(request->req_data, name, sizeof(name)) != 0) {
						return EFAULT;
					}
					for (length = 0; length < sizeof(name) && name[length] != 0; length++) {
					}
					if (length == 0) {
						return EINVAL;
					}
				}
			}
			lck_mtx_lock(&apple80211_lock);
			memcpy(ap_ssid, name, length);
			ap_ssid_length = (uint8_t)length;
			lck_mtx_unlock(&apple80211_lock);
			snprintf(said, said_size, " (AP SSID, %zu bytes)", length);
			return ap_configure(ap_ssid, ap_ssid_length, ap_frequency);
		}
		case 2:                                 /* AUTH_TYPE */
			snprintf(said, said_size, " (AP AUTH_TYPE=%d)", request->req_val);
			return 0;
		case 3:                                 /* CIPHER_KEY: hostapd's PTK/GTK requests; the kernel installs its own */
			snprintf(said, said_size, " (AP key %u bytes, handled in the kernel AP)", request->req_len);
			return 0;
		case 4: {                               /* CHANNEL */
			struct apple80211_channel channel;
			uint16_t frequency = ap_frequency;

			if (request->req_len >= sizeof(channel) && copyin(request->req_data, &channel, sizeof(channel)) == 0) {
				if (channel.channel >= 2412 && channel.channel <= 5925) {
					frequency = (uint16_t)channel.channel;
				} else if (channel.channel == 14) {
					frequency = 2484;
				} else if (channel.channel >= 1 && channel.channel <= 13) {
					frequency = (uint16_t)(2407 + 5 * channel.channel);
				} else if (channel.channel >= 32 && channel.channel <= 196) {
					frequency = (uint16_t)(5000 + 5 * channel.channel);
				}
			} else if (request->req_val >= 1 && request->req_val <= 196) {
				unsigned number = (unsigned)request->req_val;

				if (number == 14) {
					frequency = 2484;
				} else if (number <= 13) {
					frequency = (uint16_t)(2407 + 5 * number);
				} else {
					frequency = (uint16_t)(5000 + 5 * number);
				}
			}
			lck_mtx_lock(&apple80211_lock);
			ap_frequency = frequency;
			lck_mtx_unlock(&apple80211_lock);
			snprintf(said, said_size, " (AP channel %u MHz)", frequency);
			return ap_configure(ap_ssid, ap_ssid_length, ap_frequency);
		}
		case 25:                                /* HOST_AP_MODE */
			lck_mtx_lock(&apple80211_lock);
			host_ap_mode = request->req_val != 0;
			lck_mtx_unlock(&apple80211_lock);
			snprintf(said, said_size, " (AP HOST_AP_MODE=%d)", request->req_val != 0);
			if (host_ap_mode) {
				return ap_configure(ap_ssid, ap_ssid_length, ap_frequency);
			}
			return hakios_sta_ask_ap(NULL);
		case 48: {                              /* AP_IE_LIST */
			int error;

			if (request->req_len > sizeof(ap_ie_list)) {
				return EINVAL;
			}
			if (request->req_len == 0) {
				lck_mtx_lock(&apple80211_lock);
				ap_ie_len = 0;
				lck_mtx_unlock(&apple80211_lock);
				snprintf(said, said_size, " (AP_IE_LIST cleared)");
				return 0;
			}
			uint8_t *tmp = kalloc_data(sizeof(ap_ie_list), Z_WAITOK | Z_ZERO);
			if (tmp == NULL) {
				return ENOMEM;
			}
			error = copyin(request->req_data, tmp, request->req_len);
			if (error == 0) {
				lck_mtx_lock(&apple80211_lock);
				memcpy(ap_ie_list, tmp, request->req_len);
				ap_ie_len = request->req_len;
				lck_mtx_unlock(&apple80211_lock);
				snprintf(said, said_size, " (AP_IE_LIST %u bytes)", request->req_len);
			}
			kfree_data(tmp, sizeof(ap_ie_list));
			return error;
		}
		case 73: case 74: case 75: case 76: case 78:
			/* hostapd's Apple80211 driver extension (AP IE / station bookkeeping): the kernel AP does this itself */
			snprintf(said, said_size, " (hostapd AP request %d, acknowledged)", request->req_type);
			return 0;
		case 77:                               /* hostapd's AP parameters: start the kernel AP from hostapd.conf */
			snprintf(said, said_size, " (hostapd AP request 77: starting the access point)");
			return ap_configure(ap_ssid, ap_ssid_length, ap_frequency);
		default:
			break;
		}
	}
	switch (request->req_type) {
	case 20:
		return set_join(request, said, said_size);
	case 3:
		return set_key(request, said, said_size);
	case 89:                                /* eapolclient: forget the PMKs cached -- there are none */
		return 0;
	case 22:                                /* leave the network */
		return hakios_sta_ask_leave();
	case 19: {                              /* the radio's power */
		struct {
			uint32_t version, radios, state[4];
		} asked;
		int error;

		if (request->req_len < sizeof(asked) || (error = copyin(request->req_data, &asked, sizeof(asked))) != 0) {
			return request->req_len < sizeof(asked) ? EINVAL : error;
		}
		snprintf(said, said_size, " (power: %s)", asked.state[0] ? "on" : "off");
		return hakios_sta_ask_power(asked.state[0] != 0);
	}
	case 10:
		return set_scan(request, said, said_size);
	case 25: {                              /* HOST_AP_MODE: wifid starts/stops the hotspot here */
		bool start = request->req_val != 0 && request->req_val != 2 && request->req_len != 0;

		lck_mtx_lock(&apple80211_lock);
		host_ap_mode = start;
		lck_mtx_unlock(&apple80211_lock);
		printf("apple80211: %s HOST_AP_MODE %s, %u bytes\n", request->req_if_name,
		    start ? "start" : "stop", request->req_len);
		if (!start) {
			snprintf(said, said_size, " (HOST_AP_MODE stop, %u bytes)", request->req_len);
			return hakios_sta_ask_ap(NULL);
		}
		snprintf(said, said_size, " (HOST_AP_MODE start, %u bytes)", request->req_len);
		return 0;
	}
	case 26:                                /* AP_MODE */
		lck_mtx_lock(&apple80211_lock);
		ap_mode = request->req_val;
		lck_mtx_unlock(&apple80211_lock);
		snprintf(said, said_size, " (AP_MODE=%d)", request->req_val);
		return 0;
	case 48: {                              /* AP_IE_LIST */
		int error;

		if (request->req_len > sizeof(ap_ie_list)) {
			return EINVAL;
		}
		if (request->req_len == 0) {
			lck_mtx_lock(&apple80211_lock);
			ap_ie_len = 0;
			lck_mtx_unlock(&apple80211_lock);
			snprintf(said, said_size, " (AP_IE_LIST cleared)");
			return 0;
		}
		uint8_t *tmp = kalloc_data(sizeof(ap_ie_list), Z_WAITOK | Z_ZERO);
		if (tmp == NULL) {
			return ENOMEM;
		}
		error = copyin(request->req_data, tmp, request->req_len);
		if (error == 0) {
			lck_mtx_lock(&apple80211_lock);
			memcpy(ap_ie_list, tmp, request->req_len);
			ap_ie_len = request->req_len;
			lck_mtx_unlock(&apple80211_lock);
			snprintf(said, said_size, " (AP_IE_LIST %u bytes)", request->req_len);
		}
		kfree_data(tmp, sizeof(ap_ie_list));
		return error;
	}
	case 94: {                              /* VIRTUAL_IF_CREATE */
		uint8_t raw[32] = { 0 };
		uint8_t mac[6] = { 0 };
		bool mac_set = false;

		if (request->req_len > 0 && request->req_data != USER_ADDR_NULL) {
			size_t n = request->req_len < sizeof(raw) ? request->req_len : sizeof(raw);
			if (copyin(request->req_data, raw, n) == 0 && n >= 10) {
				memcpy(mac, &raw[4], sizeof(mac));
				for (unsigned i = 0; i < 6; i++) {
					mac_set |= mac[i] != 0;
				}
			}
		}
		if (!mac_set && hakios_sta_address(mac)) {
			mac[0] |= 0x02;
			mac[5] ^= 0x01;
		}
		if (!hakios_net_ap_register(mac)) {
			return ENXIO;
		}
		lck_mtx_lock(&apple80211_lock);
		ap_active = true;
		host_ap_mode = 1;
		if (ap_mode == 0) {
			ap_mode = 1;
		}
		lck_mtx_unlock(&apple80211_lock);
		hakios_net_ap_set_up(true);
		snprintf(said, said_size, " (VIRTUAL_IF_CREATE ap1)");
		if (ap_active) {
			(void)ap_configure(ap_ssid, ap_ssid_length, ap_frequency);
		}
		return 0;
	}
	case 95:                                /* VIRTUAL_IF_DELETE */
		(void)hakios_sta_ask_ap(NULL);
		lck_mtx_lock(&apple80211_lock);
		ap_active = false;
		host_ap_mode = 0;
		ap_mode = 0;
		ap_ie_len = 0;
		ap_ssid_length = 0;
		lck_mtx_unlock(&apple80211_lock);
		hakios_net_ap_set_up(false);
		snprintf(said, said_size, " (VIRTUAL_IF_DELETE ap1)");
		return 0;
	case 383:                               /* wifi_answers=1: SET_PROPERTY, taken (nothing to do with it here) */
		return answers() ? 0 : EOPNOTSUPP;
	case 51: {                              /* wifi_answers=1: COUNTRY_CODE, 8 bytes: a version word, then the code's */
		uint8_t asked[8];               /* 3 bytes (2 letters and an 802.11d qualifier) -- kept, never logged */
		int error;

		if (!answers()) {
			return EOPNOTSUPP;
		}
		if (request->req_len < sizeof(asked) || (error = copyin(request->req_data, asked, sizeof(asked))) != 0) {
			return request->req_len < sizeof(asked) ? EINVAL : error;
		}
		for (unsigned i = 4; i < 6; i++) {
			if (!((asked[i] >= 'A' && asked[i] <= 'Z') || (asked[i] >= '0' && asked[i] <= '9'))) {
				snprintf(said, said_size, " (not a country code at byte 4)");
				return EINVAL;
			}
		}
		lck_mtx_lock(&apple80211_lock);
		memcpy(country, &asked[4], sizeof(country));
		country_set = true;
		lck_mtx_unlock(&apple80211_lock);
		snprintf(said, said_size, " (a country code, kept)");
		return 0;
	}
	default:
		return EOPNOTSUPP;
	}
}

/* ---- events -------------------------------------------------------------------------------------------- */

void
hakios_apple80211_join_intent(uint64_t intent, bool pending)
{
	lck_mtx_lock(&apple80211_lock);
	join_intent = intent;
	join_pending = pending;
	assoc_told = false;
	join_result = 0;
	lck_mtx_unlock(&apple80211_lock);
}

static void
post_if(const char *ifname, uint32_t code, const void *data, uint32_t length)
{
	struct kev_msg message = { .vendor_code = KEV_VENDOR_APPLE, .kev_class = KEV_IEEE80211_CLASS, .kev_subclass = 1,
		                   .event_code = code };
	char name[16];

	memset(name, 0, sizeof(name));
	strlcpy(name, ifname, sizeof(name));
	message.dv[0].data_length = sizeof(name);
	message.dv[0].data_ptr = name;
	if (length != 0) {
		message.dv[1].data_length = length;
		message.dv[1].data_ptr = __DECONST(void *, data);
	}
	kev_post_msg(&message);
}

static void
post(uint32_t code, const void *data, uint32_t length)
{
	post_if(interface_name, code, data, length);
}

/* The stock IO80211/hostapd contract: the AP comes up on ap1 and wifid learns of it as a HOST_AP_STARTED event on en0;
 * stopping needs the mode change on en0 and an interface reset on ap1 so hostapd leaves cleanly. */
void
hakios_apple80211_ap_link(bool up)
{
	struct apple80211_link_changed link;

	memset(&link, 0, sizeof(link));
	link.down = up ? 0 : 1;
	if (up) {
		post_if(ap_interface_name, EVENT_SSID_CHANGED, NULL, 0);
		post_if(ap_interface_name, EVENT_BSSID_CHANGED, NULL, 0);
		post_if(ap_interface_name, EVENT_LINK_CHANGED, &link, sizeof(link));
		post_if(interface_name, EVENT_HOST_AP_STARTED, NULL, 0);
	} else {
		post_if(ap_interface_name, EVENT_RESET_INTERFACE, NULL, 0);
		post_if(ap_interface_name, EVENT_LINK_CHANGED, &link, sizeof(link));
		post_if(interface_name, EVENT_MODE_CHANGED, NULL, 0);
	}
	printf("apple80211: access point link %s: events posted\n", up ? "up" : "down");
}

/* While a network is joined: how it is heard, every few seconds. */
static LCK_MTX_DECLARE(rssi_lock, &apple80211_lock_group);
static thread_call_t rssi_call;
static uintptr_t rssi_generation;
static unsigned rssi_told;

static void
post_rssi(int16_t rssi, bool enhanced)          /* rssi_lock held */
{
	struct apple80211_rssi_changed told = { .rssi_known = 1, .rssi = rssi, .snr_known = 1, .snr = rssi - NOISE_FLOOR,
		                               .noise_known = 1, .noise = NOISE_FLOOR };

	if (enhanced) {
		if (rssi >= 0 || rssi < INT8_MIN) {
			return;                         /* no valid beacon sample yet */
		}
		/* The station exposes its aggregate beacon RSSI. Match alioth's two-slot ABI. */
		told.per_core_known = 1;
		told.per_core[0] = told.per_core[1] = (int8_t)rssi;
	}
	post(EVENT_RSSI_CHANGED, &told, sizeof(told));
	if (rssi_told < 4) {
		rssi_told++;
		printf("apple80211: told iOS how the network is heard: %d dBm (event %d)\n", told.rssi, EVENT_RSSI_CHANGED);
	}
}

static void
rssi_schedule(thread_call_param_t generation)  /* rssi_lock held */
{
	uint64_t deadline;

	clock_interval_to_deadline(RSSI_EVERY_SECONDS, NSEC_PER_SEC, &deadline);
	thread_call_enter1_delayed(rssi_call, generation, deadline);
}

static void
rssi_tick(__unused thread_call_param_t first, thread_call_param_t generation)
{
	struct hakios_sta_state *state = kalloc_data(sizeof(*state), Z_WAITOK | Z_ZERO);
	bool enhanced = generation != NULL;
	bool joined = false;
	int16_t rssi = 0;

	if (state != NULL) {
		hakios_sta_state(state);
		joined = state->phase == HAKIOS_STA_JOINED;
		rssi = state->bss.rssi;
		kfree_data(state, sizeof(*state));
	}
	lck_mtx_lock(&rssi_lock);
	if (joined && (!enhanced || (uintptr_t)generation == rssi_generation)) {
		post_rssi(rssi, enhanced);
		rssi_schedule(generation);
	}
	lck_mtx_unlock(&rssi_lock);
}

static void
rssi_link_changed(bool up, int16_t rssi)
{
	uint32_t enhanced = 0;

	/* wifi_rssi_event=1: report synchronously at link-up (Munch kit default). */
	PE_parse_boot_argn("wifi_rssi_event", &enhanced, sizeof(enhanced));
	if (!up && enhanced == 0) {
		return;
	}
	lck_mtx_lock(&rssi_lock);
	if (enhanced != 0) {
		/* Invalidate a refresh already running when this link changes. */
		rssi_generation++;
	}
	if (!up) {
		if (rssi_call != NULL) {
			thread_call_cancel(rssi_call);
		}
	} else {
		if (rssi_call == NULL) {
			rssi_call = thread_call_allocate(rssi_tick, NULL);
		}
		if (enhanced != 0) {
			post_rssi(rssi, true);
			if (rssi_call != NULL) {
				rssi_schedule((thread_call_param_t)rssi_generation);
			}
		} else if (rssi_call != NULL) {
			thread_call_enter(rssi_call);
		}
	}
	lck_mtx_unlock(&rssi_lock);
}

/* What the station side says has happened (drivers/wifi/hakios.sta.c calls this, on its thread or the station's). */
void
hakios_apple80211_event(enum hakios_sta_event event, int status, uint64_t intent)
{
	static unsigned said;
	bool settings = hakios_sta_settings();

	if (said < 200) {
		said++;
		printf("apple80211: the station says: %s, %d\n", event == HAKIOS_STA_POWER ? "power" : event == HAKIOS_STA_SCAN_DONE ?
		    "a scan is over" : event == HAKIOS_STA_JOIN_DONE ? "a join is over" : event == HAKIOS_STA_ASSOCIATED ?
		    "associated with an 802.1X network, its authentication begins" : "the link", status);
	}
	switch (event) {
	case HAKIOS_STA_POWER:
		post(EVENT_POWER_CHANGED, NULL, 0);
		break;
	case HAKIOS_STA_SCAN_DONE:
		lck_mtx_lock(&apple80211_lock);
		result_next = 0;
		lck_mtx_unlock(&apple80211_lock);
		post(EVENT_SCAN_DONE, NULL, 0);
		break;
	case HAKIOS_STA_ASSOCIATED: {
		/* as a driver does for 802.1X: association done now; the link comes up after the handshake (LINK, 1) */
		uint32_t early = 1;

		PE_parse_boot_argn("wifi_eap_assoc", &early, sizeof(early));
		if (early == 0) {
			break;
		}
		lck_mtx_lock(&apple80211_lock);
		if (settings && intent != join_intent) {
			lck_mtx_unlock(&apple80211_lock);
			break;
		}
		join_result = 1;
		assoc_told = true;
		lck_mtx_unlock(&apple80211_lock);
		post(EVENT_SSID_CHANGED, NULL, 0);
		post(EVENT_BSSID_CHANGED, NULL, 0);
		post(EVENT_ASSOC_DONE, NULL, 0);
		break;
	}
	case HAKIOS_STA_JOIN_DONE: {
		bool told;

		lck_mtx_lock(&apple80211_lock);
		if (settings && (intent != join_intent || (!join_pending && !assoc_told))) {
			lck_mtx_unlock(&apple80211_lock);
			break;
		}
		join_pending = false;
		join_result = status == 0 ? 1 : status == EAUTH ? 21 : status == ETIMEDOUT ? 9 : 2;
		told = assoc_told;
		assoc_told = false;
		lck_mtx_unlock(&apple80211_lock);
		if (!told) {
			post(EVENT_ASSOC_DONE, NULL, 0);
		} else if (status != 0) {
			/* (association was said to be done: what fails after it is the link lost, not a join that failed) */
			hakios_apple80211_event(HAKIOS_STA_LINK, status == 1 ? EIO : status, intent);
		}
		break;
	}
	case HAKIOS_STA_LINK: {
		struct apple80211_link_changed link = { .down = status != 1, .involuntary = status != 1 && status != 0,
			                                .reason = status != 1 && status != 0 ? 4 : 0 };      /* (4: gone, not asked) */
		struct hakios_sta_state *state = kalloc_data(sizeof(*state), Z_WAITOK | Z_ZERO);
		int16_t rssi = 0;

		if (state != NULL) {
			hakios_sta_state(state);
			link.rssi = status == 1 ? state->bss.rssi : 0;
			if (state->phase == HAKIOS_STA_JOINED) {
				rssi = state->bss.rssi;
			}
			kfree_data(state, sizeof(*state));
		}
		if (settings && intent != 0) {
			bool current;

			lck_mtx_lock(&apple80211_lock);
			current = intent == join_intent;
			lck_mtx_unlock(&apple80211_lock);
			if (!current) {
				break;
			}
		}
		if (status != 1) {
			rssi_link_changed(false, 0);
		}
		post(EVENT_SSID_CHANGED, NULL, 0);
		post(EVENT_BSSID_CHANGED, NULL, 0);
		post(EVENT_LINK_CHANGED, &link, sizeof(link));
		if (status == 1) {
			rssi_link_changed(true, rssi);
		}
		break;
	}
	}
}

/* ---- the requests as they arrive --------------------------------------------------------------------- */

/*
 * How often each kind of request came and how it fared: said when the run ends, because the
 * lines said along the way can be lost with the middle of a long log.
 */
static struct {
	int32_t type;
	bool set;
	unsigned times, answered;
	int last_error;
} kinds[96];
static unsigned kind_count;

static void
note(const struct apple80211req *request, bool is_set, int error)
{
	unsigned i;

	lck_mtx_lock(&apple80211_lock);
	for (i = 0; i < kind_count && !(kinds[i].type == request->req_type && kinds[i].set == is_set); i++) {
	}
	if (i < sizeof(kinds) / sizeof(kinds[0])) {
		if (i == kind_count) {
			kinds[kind_count++] = (typeof(kinds[0])) { .type = request->req_type, .set = is_set };
		}
		kinds[i].times++;
		kinds[i].answered += error == 0;
		kinds[i].last_error = error != 0 ? error : kinds[i].last_error;
	}
	lck_mtx_unlock(&apple80211_lock);
}

/* loader_return calls this with interrupts disabled: keep diagnostics in USB RAM. */
extern void hakios_tl(const char *, ...) __printflike(1, 2);
void
hakios_apple80211_summary(void)
{
	static bool said;

	if (said) {
		return;
	}
	said = true;
	for (unsigned i = 0; i < kind_count; i++) {
		hakios_tl("apple80211: in this run: %s %d (%s) %u times, answered %u times%s", kinds[i].set ? "set" : "get", kinds[i].type,
		    type_name(kinds[i].type), kinds[i].times, kinds[i].answered, kinds[i].last_error == 0 ? "\n" : "");
		if (kinds[i].last_error != 0) {
			hakios_tl("; the last refusal: %d%s\n", kinds[i].last_error, kinds[i].last_error == EOPNOTSUPP ? " (not built)" : "");
		}
	}
}

/*
 * (2026-12-06, W8) Boot-arg wifi_set_root=1 (default 0): a set request is root's, as Apple's driver has it -- a set
 * changes the radio for everybody: its power, the network joined (and with a join the network the kernel was given),
 * a scan; any process could switch the radio off, leave the network or join one of its choosing. Gets stay anybody's.
 * Who sets here (16.5; the 802.1X runs of 12-06 counted by their "apple80211: NAME sets" lines, and the jobs' plists):
 *   wifid          root (its job has no UserName): SET_PROPERTY, SCAN_REQ, DISASSOCIATE, ASSOCIATE, COUNTRY_CODE, 422
 *   eapolclient    CIPHER_KEY (its 802.1X key) and PMK_CACHE_CLEAR (89); it logs "START uid 501 gid 501" -- configd's
 *                  EAPOLController starts it for the user, so it may not be root: its two requests are let through
 *                  for the system's eapolclient alone (its own file, its parent configd, wifid or launchd), whatever
 *                  its user ID, so that 802.1X joins go on
 *   net_test       root (the run's jobs)
 * Each process's user IDs are said once with its first set request, switch or not ("apple80211: set requests from
 * ..."), so a run shows who would be refused.
 * from oosexgang/hakios-xnu-kernel common b26b7041: apple80211: a set request (join, power, disassociate, scan) is
 * root's, as Apple's driver has it (any process could switch the radio off or join a network of its choosing, and
 * the join wiped the kernel's standing network). (Its other parts are here already -- a scan does not restart the
 * list being read, only a join wifid asked for gets its result (join_pending) -- or in hakios.sta.c, not changed here.)
 */
#define EAPOLCLIENT_PATH        "/System/Library/SystemConfiguration/EAPOLController.bundle/eapolclient"

extern struct proc *current_proc(void);        /* (sys/vm.h's) */

static bool
exec_path(proc_t p, char *path, int size)
{
	vnode_t vp = proc_getexecutablevnode(p);
	int len = size;
	bool ok;

	path[0] = 0;
	if (vp == NULLVP) {
		return false;
	}
	ok = vn_getpath(vp, path, &len) == 0;
	vnode_put(vp);
	if (!ok) {
		path[0] = 0;
	}
	return ok;
}

/* The system's eapolclient, as configd (or wifid, or launchd) started it. */
static bool
system_eapolclient(void)
{
	proc_t self = current_proc(), parent;
	char path[96];
	bool ok = false;

	if (!exec_path(self, path, sizeof(path)) || strcmp(path, EAPOLCLIENT_PATH) != 0) {
		return false;
	}
	if (proc_ppid(self) == 1) {
		return true;
	}
	parent = proc_find(proc_ppid(self));
	if (parent != PROC_NULL) {
		ok = exec_path(parent, path, sizeof(path)) && (strcmp(path, "/usr/libexec/configd") == 0 ||
		    strcmp(path, "/usr/sbin/wifid") == 0);
		proc_rele(parent);
	}
	return ok;
}

/* EPERM if this set request may not be made by the process running now (wifi_set_root=1). */
static int
set_allowed(const struct apple80211req *request)
{
	static int root_only = -1;
	static struct {
		int pid;
	} told[24];
	static unsigned told_count, refused;
	kauth_cred_t cred = kauth_cred_get();
	int pid = proc_selfpid();
	bool first = true;

	if (root_only < 0) {
		uint32_t on = 0;

		PE_parse_boot_argn("wifi_set_root", &on, sizeof(on));
		root_only = on != 0;
		if (root_only) {
			printf("apple80211: set requests are root's (wifi_set_root=1; the system's eapolclient keeps its keys)\n");
		}
	}
	lck_mtx_lock(&apple80211_lock);
	for (unsigned i = 0; i < told_count && first; i++) {
		first = told[i].pid != pid;
	}
	if (first && told_count < sizeof(told) / sizeof(told[0])) {
		told[told_count++].pid = pid;
	} else {
		first = false;
	}
	lck_mtx_unlock(&apple80211_lock);
	if (first) {
		printf("apple80211: set requests from pid %d: uid %d, real uid %d%s\n", pid, kauth_cred_getuid(cred),
		    kauth_cred_getruid(cred), root_only && !kauth_cred_issuser(cred) ? " (not root: wifi_set_root=1 applies)" : "");
	}
	if (!root_only || kauth_cred_issuser(cred)) {
		return 0;
	}
	if ((request->req_type == 3 || request->req_type == 89) && system_eapolclient()) {
		return 0;
	}
	if (refused++ < 32) {
		printf("apple80211: pid %d (uid %d) may not set %d (%s): root's (wifi_set_root=1)\n", pid,
		    kauth_cred_getuid(cred), request->req_type, type_name(request->req_type));
	}
	return EPERM;
}

/* An Apple80211 request for the radio's interface, from the process that is running now. */
errno_t
hakios_apple80211_ioctl(u_long command, void *data)
{
	static unsigned said, ap_said;
	struct apple80211req *request = data;
	char who[32] = "?", what[200] = "";
	bool is_set = command == SIOCSA80211;
	bool is_ap = false;
	bool hotspot;
	int error;

	if (command != SIOCSA80211 && command != SIOCGA80211) {
		return EOPNOTSUPP;
	}
	is_ap = memcmp(request->req_if_name, ap_interface_name, sizeof("ap1")) == 0;
	if (hakios_sta_settings()) {
		if (memcmp(request->req_if_name, interface_name, sizeof("en0")) != 0 &&
		    memcmp(request->req_if_name, ap_interface_name, sizeof("ap1")) != 0) {
			return ENXIO;
		}
		if (request->req_len != 0 && request->req_data == USER_ADDR_NULL) {
			return EFAULT;
		}
	}
	proc_selfname(who, sizeof(who));
	if (is_set && (error = set_allowed(request)) != 0) {
		snprintf(what, sizeof(what), " (wifi_set_root=1: not root's)");
	} else {
		error = is_set ? set(request, what, sizeof(what)) : get(request);
	}
	note(request, is_set, error);
	hotspot = is_ap || request->req_type == 19 || request->req_type == 20 || request->req_type == 22 ||
	    request->req_type == 24 || request->req_type == 25 || request->req_type == 42 ||
	    (request->req_type >= 73 && request->req_type <= 78) || request->req_type == 94 ||
	    request->req_type == 95 || request->req_type == 383;
	/* (a request that is repeated for ever is said a few hundred times; the hotspot gets its own count) */
	if (hotspot || said < 800) {
		if (said < 800) {
			said++;
		}
		if (is_ap) {
			ap_said++;
		}
		printf("apple80211: %s %s %d (%s), value %d, %u bytes%s: %s", who, is_set ? "sets" : "gets", request->req_type,
		    type_name(request->req_type), request->req_val, request->req_len, what, error == 0 ? "answered\n" : error ==
		    EOPNOTSUPP ? "REFUSED\n" : "");
		if (error != 0 && error != EOPNOTSUPP) {
			printf("error %d\n", error);
		}
	}
	return error;
}
