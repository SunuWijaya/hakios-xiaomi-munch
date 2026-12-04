/*
 * The NFC chip of the Redmi K40 / POCO F3 (alioth): an NXP SN100U (Android's "nq-nci", NCI over I2C). Every
 * address and number below is the phone's own, from Android's device tree (device/live.dts.txt: nq@28 and its
 * pinctrl states) and Xiaomi's kernel (drivers/nfc/nq-nci.c of MiCode/Xiaomi_Kernel_OpenSource, alioth-r-oss):
 *
 *   I2C        address 0x28 on QUP wrapper 0's serial engine 1 (i2c@984000, function qup1 on GPIO 4 data and 5
 *              clock; 1 MHz under Android). Done by hand here, as hakios.haptic.c does its bus: the two pins
 *              taken for each transaction and given back as they were found, at 100 kHz at most -- so neither the
 *              serial engine's I2C firmware nor its clock is needed.
 *   VEN        GPIO 83, the chip's enable: low = off. Out of the bootloader it is HIGH (run 005753, 12-05: an
 *              output, high): the chip is on, idle, through an iOS run unless nfc=N switches it off. It
 *              sends nothing and has no RF field without a host's RF_DISCOVER.
 *   FIRM       GPIO 110, download mode for the chip's firmware when high. NEVER raised here: held low before the
 *              chip is switched on, and the switching-on refused if it does not read low.
 *   IRQ        GPIO 111, high while the chip has a packet for us (polled, not an interrupt)
 *   CLKREQ     GPIO 7, the chip asking for a clock (Android's node has no clock to give: only read and logged)
 *   supply     none switched: the node has no regulator (VBAT and the 1.8 V I/O are always on)
 *
 * Nothing here is done unless a boot-arg asks for it:
 *
 *   nfc=1      the handshake, as Xiaomi's driver checks the chip at its start: VEN low 10 ms, then high; the
 *              packets the chip sends of itself read; CORE_RESET (Reset Type 0: keep the configuration) and its
 *              answer and notification (the chip type and its firmware's version); CORE_INIT (NCI 2.0) and its
 *              answer (the RF interfaces it offers); then VEN low again. Every packet logged ("nfc:").
 *   nfc=2      (later) the reader: RF discovery for ISO-DEP (NFC-A / NFC-B) and NFC-F, and /dev/hakios-nfc for
 *              the NFC Reader app (work/ios-nfcreader: one command to the card, its answer back).
 *
 * Volatile only, whatever asks: no firmware download (FIRM stays low), no CORE_SET_CONFIG or proprietary writes,
 * no NFCEE or secure element, no card emulation, no RF field in step 1. At the run's end (and on a panic's way out)
 * VEN goes low: the chip off (the bootloader leaves it on; Android's driver switches it itself after the reboot).
 */
#include <kern/clock.h>
#include <kern/thread.h>
#include <kern/sched_prim.h>
#include <libkern/libkern.h>
#include <mach/mach_types.h>
#include <machine/machine_routines.h>
#include <pexpert/pexpert.h>
#include <sys/systm.h>

extern vm_offset_t ml_io_map(vm_offset_t phys_addr, vm_size_t size);
extern kern_return_t thread_terminate(thread_t thread);
extern void loader_log_putc(char c);
extern void thread_set_thread_name(thread_t thread, const char *name);

void hakios_nfc_init(void);
void hakios_nfc_quiesce(void);

static vm_offset_t tlmm;
static uint32_t level;
static bool powered, leaving;

/* every line to the loader's log as well (and to the console when that may be written) */
static int say(const char *format, ...) __printflike(1, 2);

static int
say(const char *format, ...)
{
	char line[300];
	va_list list;
	int length;

	va_start(list, format);
	length = vsnprintf(line, sizeof(line), format, list);
	va_end(list);
	for (const char *c = line; *c != 0; c++) {
		loader_log_putc(*c);
	}
	if (!leaving && ml_get_interrupts_enabled()) {
		printf("%s", line);
	}
	return length;
}

static inline uint32_t
rd(vm_offset_t address)
{
	return *(volatile uint32_t *)address;
}

static inline void
wr(vm_offset_t address, uint32_t value)
{
	*(volatile uint32_t *)address = value;
}

static void
spin_us(uint32_t us)
{
	uint64_t until;

	nanoseconds_to_absolutetime((uint64_t)us * NSEC_PER_USEC, &until);
	until += mach_absolute_time();
	while (mach_absolute_time() < until) {
	}
}

static void
wait_ms(uint32_t ms)
{
	if (leaving) {
		spin_us(ms * 1000);
	} else {
		delay_for_interval(ms, NSEC_PER_MSEC);
	}
}

/* ---- pins ------------------------------------------------------------------------------------------ */

/* kona's pin controller is three tiles (hakios.goodix.c); all six of these pins are in the north one */
#define TLMM_NORTH_PHYS         0x0f900000UL
#define TLMM_TILE_SIZE          0x90000UL                       /* (pins 0 to 143) */
#define GPIO_CFG(n)             (tlmm + 0x1000UL * (n))         /* [1:0] pull, [5:2] function, [8:6] drive, [9] output */
#define GPIO_IO(n)              (GPIO_CFG(n) + 4)               /* bit 0 in, bit 1 out */
#define CFG_PULL_UP             3
#define CFG_OUTPUT              (1u << 9)

#define PIN_SDA                 4
#define PIN_SCL                 5
#define PIN_CLKREQ              7
#define PIN_VEN                 83
#define PIN_FIRM                110
#define PIN_IRQ                 111

static const struct {
	unsigned pin;
	const char *name;
} pins[] = {
	{ PIN_SDA, "I2C data" }, { PIN_SCL, "I2C clock" }, { PIN_CLKREQ, "CLKREQ" }, { PIN_VEN, "VEN" },
	{ PIN_FIRM, "FIRM" }, { PIN_IRQ, "IRQ" },
};
static uint32_t found_cfg[6];

static bool
level_of(unsigned pin)
{
	return rd(GPIO_IO(pin)) & 1;
}

/* a GPIO output (function 0, 2 mA, no pull) at `high': the level set before the output is enabled (no glitch) */
static void
output(unsigned pin, bool high)
{
	wr(GPIO_IO(pin), high ? 2 : 0);
	wr(GPIO_CFG(pin), (rd(GPIO_CFG(pin)) & ~0x3ffu) | CFG_OUTPUT);
	(void)rd(GPIO_CFG(pin));
}

/* a GPIO input with a pull-up (Android's nfc_int_active / nfc_clk_req_active) */
static void
input_pulled_up(unsigned pin)
{
	wr(GPIO_CFG(pin), (rd(GPIO_CFG(pin)) & ~0x3ffu) | CFG_PULL_UP);
	(void)rd(GPIO_CFG(pin));
}

static void
log_pins(const char *when)
{
	say("nfc: pins %s:", when);
	for (unsigned i = 0; i < sizeof(pins) / sizeof(pins[0]); i++) {
		uint32_t cfg = rd(GPIO_CFG(pins[i].pin)), io = rd(GPIO_IO(pins[i].pin));

		say(" %s(gpio%u) cfg %#x fn %u %s reads %u;", pins[i].name, pins[i].pin, cfg & 0x3ff, (cfg >> 2) & 0xf,
		    cfg & CFG_OUTPUT ? (io & 2 ? "out-high" : "out-low") : "in", io & 1);
	}
	say("\n");
}

/* ---- I2C by hand (as in hakios.haptic.c, its careful timing) ----------------------------------------- */

#define NFC_ADDRESS             0x28

static void
half_bit(void)
{
	spin_us(5);                     /* 100 kHz at most */
}

static void
line(unsigned pin, bool high)
{
	wr(GPIO_IO(pin), 0);
	wr(GPIO_CFG(pin), CFG_PULL_UP | (high ? 0 : CFG_OUTPUT));
	(void)rd(GPIO_CFG(pin));        /* (the write has reached the pin once this read is back) */
}

static void
clock_up(void)
{
	line(PIN_SCL, true);
	for (unsigned stretched = 0; !level_of(PIN_SCL) && stretched < 100; stretched++) {
		half_bit();
	}
}

static void
i2c_start(void)
{
	half_bit();                     /* (the clock low a whole low time: an ACK before is let go of) */
	line(PIN_SDA, true);
	for (unsigned waited = 0; !level_of(PIN_SDA) && waited < 20; waited++) {
		half_bit();
	}
	spin_us(1);
	clock_up();
	half_bit();
	line(PIN_SDA, false);
	half_bit();
	line(PIN_SCL, false);
	half_bit();
}

static void
i2c_stop(void)
{
	line(PIN_SDA, false);
	half_bit();
	clock_up();
	half_bit();
	line(PIN_SDA, true);
	half_bit();
}

static bool
i2c_bit(bool out)
{
	bool in;

	line(PIN_SDA, out);
	half_bit();
	clock_up();
	half_bit();
	in = level_of(PIN_SDA);
	line(PIN_SCL, false);
	spin_us(1);                     /* (the data line held past the clock's fall before it changes) */
	return in;
}

static bool
i2c_write(uint8_t byte)
{
	for (int bit = 7; bit >= 0; bit--) {
		i2c_bit((byte >> bit) & 1);
	}
	return !i2c_bit(true);
}

static uint8_t
i2c_read(bool more)
{
	uint8_t byte = 0;

	for (int bit = 7; bit >= 0; bit--) {
		byte = (uint8_t)(byte << 1 | i2c_bit(true));
	}
	i2c_bit(!more);
	return byte;
}

static uint32_t taken_cfg[2], taken_io[2];

static void
bus_give_back(void)
{
	wr(GPIO_IO(PIN_SDA), taken_io[0] & 2);
	wr(GPIO_IO(PIN_SCL), taken_io[1] & 2);
	wr(GPIO_CFG(PIN_SDA), taken_cfg[0]);
	wr(GPIO_CFG(PIN_SCL), taken_cfg[1]);
}

static bool
bus_take(void)
{
	taken_cfg[0] = rd(GPIO_CFG(PIN_SDA));
	taken_cfg[1] = rd(GPIO_CFG(PIN_SCL));
	taken_io[0] = rd(GPIO_IO(PIN_SDA));
	taken_io[1] = rd(GPIO_IO(PIN_SCL));
	line(PIN_SDA, true);
	line(PIN_SCL, true);
	half_bit();
	if (!level_of(PIN_SDA) || !level_of(PIN_SCL)) {
		bool sda = level_of(PIN_SDA), scl = level_of(PIN_SCL);

		bus_give_back();
		say("nfc: the I2C bus is not at rest (gpio%u reads %u, gpio%u reads %u): not touched\n", PIN_SDA, sda,
		    PIN_SCL, scl);
		return false;
	}
	return true;
}

/* one write transaction: false if the chip did not acknowledge (its address or a byte) */
static bool
i2c_send(const uint8_t *bytes, unsigned count)
{
	bool answered;

	if (!bus_take()) {
		return false;
	}
	i2c_start();
	answered = i2c_write(NFC_ADDRESS << 1);
	for (unsigned i = 0; answered && i < count; i++) {
		answered = i2c_write(bytes[i]);
	}
	i2c_stop();
	bus_give_back();
	return answered;
}

/* one read transaction of `count' bytes */
static bool
i2c_receive(uint8_t *bytes, unsigned count)
{
	bool answered;

	if (!bus_take()) {
		return false;
	}
	i2c_start();
	answered = i2c_write(NFC_ADDRESS << 1 | 1);
	for (unsigned i = 0; answered && i < count; i++) {
		bytes[i] = i2c_read(i + 1 < count);
	}
	i2c_stop();
	bus_give_back();
	return answered;
}

/* ---- NCI ------------------------------------------------------------------------------------------- */

#define NCI_MAX                 (3 + 255)

static void
log_packet(const char *what, const uint8_t *p, unsigned length)
{
	char hex[3 * NCI_MAX + 1];
	unsigned n = 0;

	for (unsigned i = 0; i < length && n + 4 < sizeof(hex); i++) {
		n += (unsigned)snprintf(hex + n, sizeof(hex) - n, "%s%02x", i ? " " : "", p[i]);
	}
	hex[n] = 0;
	say("nfc: %s (%u bytes): %s\n", what, length, hex);
}

/*
 * A command to the chip. A chip in standby may not acknowledge the first byte that wakes it: Xiaomi's driver
 * (nqx_standby_write) tries again after 1 ms, three times.
 */
static bool
nci_send(const char *what, const uint8_t *packet, unsigned length)
{
	for (unsigned attempt = 1; attempt <= 3; attempt++) {
		if (i2c_send(packet, length)) {
			log_packet(what, packet, length);
			return true;
		}
		spin_us(1000);
	}
	say("nfc: %s: the chip did not acknowledge (3 attempts)\n", what);
	return false;
}

/*
 * A packet from the chip, once IRQ says there is one (`wait_ms' at most): its header (3 bytes) in one read, then
 * the payload its header announces in another -- as NXP's own HAL reads this chip. The length, 0 if IRQ stayed
 * low, -1 if the chip did not answer the read.
 */
static int
nci_receive(uint8_t *packet, unsigned wait)
{
	unsigned waited = 0;

	while (!level_of(PIN_IRQ)) {
		if (waited >= wait) {
			return 0;
		}
		wait_ms(1);
		waited++;
	}
	if (!i2c_receive(packet, 3)) {
		return -1;
	}
	if (packet[2] != 0 && !i2c_receive(packet + 3, packet[2])) {
		return -1;
	}
	return 3 + packet[2];
}

/* whatever the chip has for us, read and logged until IRQ stays low `quiet' ms; how many packets */
static unsigned
nci_drain(const char *why, unsigned quiet)
{
	uint8_t packet[NCI_MAX];
	unsigned count = 0;
	int length = 0;

	while (count < 8 && (length = nci_receive(packet, quiet)) > 0) {
		char what[48];

		snprintf(what, sizeof(what), "packet %s", why);
		log_packet(what, packet, (unsigned)length);
		count++;
	}
	if (length < 0) {
		say("nfc: IRQ high but the chip did not answer the read\n");
	}
	return count;
}

static const char *
rf_interface_name(uint8_t interface)
{
	switch (interface) {
	case 0x00: return "NFCEE direct";
	case 0x01: return "Frame";
	case 0x02: return "ISO-DEP";
	case 0x03: return "NFC-DEP";
	case 0x80: return "NXP MIFARE";
	default: return "other";
	}
}

/* CORE_RESET_NTF (NCI 2.0): trigger, configuration status, NCI version, manufacturer, its information */
static void
decode_reset_ntf(const uint8_t *p, unsigned length)
{
	static const char *triggers[] = { "an unrecoverable error", "power-on", "CORE_RESET_CMD" };
	unsigned l = p[2];

	if (length < 8 || p[0] != 0x60 || p[1] != 0x00) {
		return;
	}
	say("nfc: reset by %s, configuration %s, NCI %u.%u, manufacturer %#x%s\n",
	    p[3] < 3 ? triggers[p[3]] : "(other)", p[4] == 0 ? "kept" : "reset", p[5] >> 4, p[5] & 0xf, p[6],
	    p[6] == 0x04 ? " (NXP)" : "");
	if (l >= 4 + 1 + 4) {   /* (Xiaomi's driver: the last four bytes are the chip type, ROM, firmware major, minor) */
		const uint8_t *e = p + 3 + l;
		uint8_t type = e[-4];

		say("nfc: chip type %#x%s, ROM %#x, firmware %02x.%02x\n", type,
		    type == 0xa3 ? " (SN100 A)" : type == 0xa4 ? " (SN100 B)" : "", e[-3], e[-2], e[-1]);
	}
}

/* CORE_INIT_RSP (NCI 2.0): status, features (4), connections, routing (2), control payload, HCI (2), NFC-V (2),
 * the RF interfaces */
static void
decode_init_rsp(const uint8_t *p, unsigned length)
{
	if (length < 4 || p[0] != 0x40 || p[1] != 0x01) {
		return;
	}
	if (p[3] != 0x00) {
		say("nfc: CORE_INIT refused, status %#x\n", p[3]);
		return;
	}
	if (length < 3 + 14) {
		say("nfc: CORE_INIT answered (not NCI 2.0's layout)\n");
		return;
	}
	unsigned count = p[3 + 13], at = 3 + 14;

	say("nfc: CORE_INIT OK: features %02x%02x%02x%02x, %u logical connections, control payload %u, %u RF interfaces:",
	    p[4], p[5], p[6], p[7], p[8], p[11], count);
	for (unsigned i = 0; i < count && at + 2 <= length; i++) {
		say(" %#x %s%s", p[at], rf_interface_name(p[at]), p[at + 1] ? " (+ extensions)" : "");
		at += 2 + p[at + 1];
	}
	say("\n");
}

/* ---- the chip on and off ----------------------------------------------------------------------------- */

static void
chip_off(void)
{
	output(PIN_VEN, false);
	output(PIN_FIRM, false);
	powered = false;
}

/* VEN low 10 ms, then high (Xiaomi's nfcc_hw_check), FIRM held low first; false if FIRM would not read low */
static bool
chip_on(void)
{
	output(PIN_FIRM, false);
	spin_us(10);
	if (level_of(PIN_FIRM)) {
		say("nfc: FIRM (gpio%u) does not read low after being driven low: the chip is NOT switched on\n", PIN_FIRM);
		return false;
	}
	input_pulled_up(PIN_IRQ);
	input_pulled_up(PIN_CLKREQ);
	output(PIN_VEN, false);
	wait_ms(10);
	output(PIN_VEN, true);
	powered = true;
	wait_ms(10);
	return true;
}

static void
nfc_thread(void *arg __unused, wait_result_t wr_unused __unused)
{
	static const uint8_t core_reset[] = { 0x20, 0x00, 0x01, 0x00 };         /* Reset Type 0: keep the configuration */
	static const uint8_t core_init[] = { 0x20, 0x01, 0x02, 0x00, 0x00 };    /* NCI 2.0: no features asked for */
	uint8_t packet[NCI_MAX];
	int length;
	bool sent = false;

	tlmm = ml_io_map(TLMM_NORTH_PHYS, TLMM_TILE_SIZE);
	if (tlmm == 0) {
		say("nfc: the pin controller cannot be mapped\n");
		goto out;
	}
	for (unsigned i = 0; i < sizeof(pins) / sizeof(pins[0]); i++) {
		found_cfg[i] = rd(GPIO_CFG(pins[i].pin));
	}
	log_pins("as found");
	for (unsigned attempt = 1; attempt <= 3 && !sent; attempt++) {
		if (!chip_on()) {
			goto out;
		}
		say("nfc: VEN up (attempt %u); IRQ reads %u, CLKREQ reads %u\n", attempt, level_of(PIN_IRQ),
		    level_of(PIN_CLKREQ));
		(void)nci_drain("the chip sent of itself", 50);
		sent = nci_send("CORE_RESET_CMD", core_reset, sizeof(core_reset));
		if (!sent) {
			chip_off();
			wait_ms(10);
		}
	}
	if (!sent) {
		say("nfc: no answer on I2C at %#x: the chip is not there, or not powered\n", NFC_ADDRESS);
		goto off;
	}
	/* the answer, then the notification (Xiaomi's driver: 60 ms, then 30 ms more; IRQ is waited for here) */
	length = nci_receive(packet, 200);
	if (length > 0) {
		log_packet("CORE_RESET_RSP", packet, (unsigned)length);
	} else {
		say("nfc: no CORE_RESET_RSP (%s)\n", length == 0 ? "IRQ stayed low 200 ms" : "the read failed");
		goto off;
	}
	length = nci_receive(packet, 200);
	if (length > 0) {
		log_packet("CORE_RESET_NTF", packet, (unsigned)length);
		decode_reset_ntf(packet, (unsigned)length);
	} else {
		say("nfc: no CORE_RESET_NTF (an NCI 1.x chip answers in the RSP alone)\n");
	}
	if (nci_send("CORE_INIT_CMD", core_init, sizeof(core_init))) {
		length = nci_receive(packet, 200);
		if (length > 0) {
			log_packet("CORE_INIT_RSP", packet, (unsigned)length);
			decode_init_rsp(packet, (unsigned)length);
		} else {
			say("nfc: no CORE_INIT_RSP\n");
		}
	}
	(void)nci_drain("after CORE_INIT", 50);
off:
	chip_off();
	for (unsigned i = 0; i < sizeof(pins) / sizeof(pins[0]); i++) {
		if (pins[i].pin == PIN_IRQ || pins[i].pin == PIN_CLKREQ) {
			wr(GPIO_CFG(pins[i].pin), found_cfg[i]);        /* (the inputs as they were found) */
		}
	}
	log_pins("at the end (VEN and FIRM driven low: the chip off)");
out:
	say("nfc: done\n");
	thread_terminate(current_thread());
}

void
hakios_nfc_init(void)
{
	thread_t thread;

	if (!PE_parse_boot_argn("nfc", &level, sizeof(level)) || level == 0) {
		return;
	}
	if (level > 1) {
		say("nfc: nfc=%u: only step 1 (the handshake) exists yet; doing that\n", level);
		level = 1;
	}
	say("nfc: nfc=1: the NFC chip's handshake (CORE_RESET, CORE_INIT; nothing written that lasts), then off\n");
	if (kernel_thread_start(nfc_thread, NULL, &thread) == KERN_SUCCESS) {
		thread_set_thread_name(thread, "nfc:nfc_thread");
		thread_deallocate(thread);
	}
}

/* At the run's end and on a panic's way out: the chip off, if it was switched on. */
void
hakios_nfc_quiesce(void)
{
	if (powered && tlmm != 0) {
		leaving = true;
		chip_off();
		say("nfc: at the run's end: the chip switched off (VEN low)\n");
	}
}
