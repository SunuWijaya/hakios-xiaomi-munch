/*
 * hakios.pd.c (2026-12-04): USB Power Delivery on the K40's own PD PHY (PM8150B, SPMI peripheral 0x217 at 0x1700),
 * boot-arg usb_pd=1 (off by default; with usb=2/3's automatic roles only: hakios.otg.c starts this). What for: a
 * USB-C hub with a charger on it is the port's SOURCE (Rp), so the phone is its sink and, by Type-C's default, a USB
 * device -- its keyboard, its disk are not this phone's. With PD the phone takes a 5 V contract from the hub
 * (charging) and swaps the DATA role (DR_Swap) to become the host (hakios.pd_pe.c, the policy engine, tested on the
 * computer by work/test/pd_pe_test.c); hakios.otg.c's role_step then switches the controller to host mode as for an
 * OTG adapter. The power role is never swapped: the hub keeps powering the port and its devices.
 *
 * The PHY (registers as Linux's qcom_pmic_typec_pdphy.c has them): MSG_CONFIG 0x40 ([3] data role DFP, [2] power
 * role source, [1:0] the revision: 1 = 2.0), TX_SIZE 0x42 (bytes - 1), TX_CONTROL 0x44 ([0] send a message, [1] a
 * signal, [4:2] frame type, [6:5] retries), EN_CONTROL 0x46, RX_SIZE 0x48 (bytes - 1), RX_STATUS 0x4a, RX_ACKNOWLEDGE
 * 0x4b (0: the receive buffer given back to the PHY), FRAME_FILTER 0x4c (0x21: SOP and hard reset), the transmit
 * buffer 0x60 (header) / 0x62 (data), the receive buffer 0x80. GoodCRC is the PHY's own. Its events (the device tree's
 * order: sig-tx, sig-rx, msg-tx, msg-rx, msg-tx-failed, msg-tx-discarded, msg-rx-discarded, fr-swap) are polled in
 * the latched status 0x18 and cleared at 0x14 -- never enabled as interrupts (INT_EN untouched).
 *
 * Timing: a sink answers Source_Capabilities with its Request within tSenderResponse (24 ms) and a DR_Swap within
 * tReceiverResponse (15 ms) -- the PHY is looked at every millisecond while this phone is attached as a sink (and
 * every 100 ms otherwise, the PHY off). Only after the port has been free once (the loader's computer cable out:
 * hakios_otg_dual_role), so a run on the loader's cable never talks PD to the computer.
 *
 * Its first runs will tell what the polling sees: the first latched values, RX_ACKNOWLEDGE's and the sizes are said
 * (pd: ... lines), and a message the PHY never reports as sent is taken as sent after 20 ms (said).
 */
#include <kern/clock.h>
#include <kern/thread.h>
#include <libkern/libkern.h>
#include <pexpert/pexpert.h>
#include <sys/systm.h>
#include <stdbool.h>

#include "hakios.pd_pe.h"

/* (as hakios.otg.c declares them: not in the headers a bsd/dev file sees) */
extern kern_return_t thread_terminate(thread_t thread);
extern void thread_set_thread_name(thread_t thread, const char *name);

extern bool hakios_otg_pdphy_read(uint8_t reg, uint8_t *bytes, uint32_t count);
extern bool hakios_otg_pdphy_write(uint8_t reg, uint8_t value);
extern int hakios_otg_typec_sink(void);
extern bool hakios_otg_dual_role(void);
extern int umi_rpmh_pdphy_ldo(void);

bool hakios_pd_host(void);
void hakios_pd_start(void);
void hakios_pd_stop(void);

#define PDPHY_INT_SET_TYPE      0x11
#define PDPHY_INT_POL_HIGH      0x12
#define PDPHY_INT_POL_LOW       0x13
#define PDPHY_INT_LATCHED_CLR   0x14
#define PDPHY_INT_LATCHED_STS   0x18
#define PDPHY_MSG_CONFIG        0x40
#define PDPHY_TX_SIZE           0x42
#define PDPHY_TX_CONTROL        0x44
#define PDPHY_EN_CONTROL        0x46
#define PDPHY_RX_SIZE           0x48
#define PDPHY_RX_STATUS         0x4a
#define PDPHY_RX_ACK            0x4b
#define PDPHY_FRAME_FILTER      0x4c
#define PDPHY_TX_BUF_HDR        0x60
#define PDPHY_TX_BUF_DATA       0x62
#define PDPHY_RX_BUF            0x80

#define MSG_CONFIG_DATA_DFP     0x08
#define MSG_CONFIG_POWER_SRC    0x04
#define MSG_CONFIG_REV_MASK     0x03
#define TX_SEND_MSG             0x01
#define TX_RETRIES_3            0x60    /* (PD 2.0: nRetryCount 3) */
#define FRAME_FILTER_SOP_HR     0x21

#define IRQ_SIG_TX              0x01
#define IRQ_SIG_RX              0x02    /* a hard reset signalled to us */
#define IRQ_MSG_TX              0x04    /* sent: GoodCRC in */
#define IRQ_MSG_RX              0x08
#define IRQ_MSG_TX_FAILED       0x10
#define IRQ_MSG_TX_DISCARDED    0x20
#define IRQ_MSG_RX_DISCARDED    0x40

static bool pd_wanted, pd_stopping, phy_on, ldo_voted;
static volatile bool pd_dfp;            /* the policy engine made this phone the data host */
static struct pd_pe pe;
static unsigned said_raw;               /* (the first few raw polling values said) */
static uint64_t rx_count, tx_count, polls;

static uint64_t
now_ms(void)
{
	uint64_t ns;

	absolutetime_to_nanoseconds(mach_absolute_time(), &ns);
	return ns / NSEC_PER_MSEC;
}

static void
phy_say(void *ctx, const char *line)
{
	(void)ctx;
	printf("pd: %s\n", line);
}

static bool
w(uint8_t reg, uint8_t value)
{
	return hakios_otg_pdphy_write(reg, value);
}

static uint8_t
r(uint8_t reg)
{
	uint8_t v = 0xff;

	(void)hakios_otg_pdphy_read(reg, &v, 1);
	return v;
}

static void
phy_set_roles(void *ctx, int data_dfp, int power_source)
{
	uint8_t cfg = r(PDPHY_MSG_CONFIG);

	(void)ctx;
	if (cfg == 0xff) {
		printf("pd: MSG_CONFIG unread: the roles not set\n");
		return;
	}
	cfg = (uint8_t)((cfg & ~(MSG_CONFIG_DATA_DFP | MSG_CONFIG_POWER_SRC)) | (data_dfp ? MSG_CONFIG_DATA_DFP : 0) |
	    (power_source ? MSG_CONFIG_POWER_SRC : 0));
	(void)w(PDPHY_MSG_CONFIG, cfg);
}

static void
phy_data_role(void *ctx, int dfp)
{
	(void)ctx;
	pd_dfp = dfp != 0;      /* (hakios.otg.c's role_step looks at it within 500 ms: host mode on or off) */
}

/* 0: handed to the PHY; 2: a received message is waiting in the PHY (ours discarded, as the PHY would) */
static int
phy_tx(void *ctx, const struct pd_msg *m)
{
	unsigned count = PD_HDR_COUNT(m->header), size = 2 + 4 * count;
	bool ok = true;

	(void)ctx;
	if (r(PDPHY_RX_ACK) != 0 && (r(PDPHY_INT_LATCHED_STS) & IRQ_MSG_RX) != 0) {
		return 2;
	}
	ok &= w(PDPHY_TX_CONTROL, 0);
	(void)r(PDPHY_TX_CONTROL);              /* (as Linux: the read gives the write time to latch) */
	ok &= w(PDPHY_TX_BUF_HDR, (uint8_t)m->header);
	ok &= w(PDPHY_TX_BUF_HDR + 1, (uint8_t)(m->header >> 8));
	for (unsigned i = 0; i < 4 * count; i++) {
		ok &= w((uint8_t)(PDPHY_TX_BUF_DATA + i), (uint8_t)(m->obj[i / 4] >> (8 * (i % 4))));
	}
	ok &= w(PDPHY_TX_SIZE, (uint8_t)(size - 1));
	ok &= w(PDPHY_TX_CONTROL, 0);
	ok &= w(PDPHY_TX_CONTROL, TX_RETRIES_3 | TX_SEND_MSG);         /* (frame type 0: SOP) */
	tx_count++;
	return ok ? 0 : 1;
}

static const struct pd_pe_ops ops = { phy_tx, phy_set_roles, phy_data_role, phy_say };

static void
phy_stop(void)
{
	(void)w(PDPHY_TX_CONTROL, 0);
	(void)w(PDPHY_FRAME_FILTER, 0);
	(void)w(PDPHY_EN_CONTROL, 0);
	phy_on = false;
}

static bool
phy_start(void)
{
	uint8_t cfg;
	bool ok = true;

	if (!ldo_voted) {
		ldo_voted = true;
		int error = umi_rpmh_pdphy_ldo();       /* (vdd-pdphy: PM8150 L2 at 3.072 V, the device tree's) */

		printf("pd: the PD PHY's supply (PM8150 L2, 3.072 V) voted on: %s\n", error == 0 ? "OK" : "FAILED");
	}
	/* edge, rising, for the latched bits; cleared; never enabled as interrupts */
	ok &= w(PDPHY_INT_SET_TYPE, 0xff);
	ok &= w(PDPHY_INT_POL_HIGH, 0xff);
	ok &= w(PDPHY_INT_POL_LOW, 0x00);
	ok &= w(PDPHY_INT_LATCHED_CLR, 0xff);
	/* reset (as Linux: off, 400-500 us, on): the revision 2.0, the roles UFP + sink, then the frames let in */
	phy_stop();
	delay(500);
	cfg = r(PDPHY_MSG_CONFIG);
	if (cfg == 0xff) {
		printf("pd: MSG_CONFIG unread: the PD PHY is not answering: no PD\n");
		return false;
	}
	ok &= w(PDPHY_MSG_CONFIG, (uint8_t)((cfg & ~(MSG_CONFIG_REV_MASK | MSG_CONFIG_DATA_DFP | MSG_CONFIG_POWER_SRC)) | PD_REV20));
	ok &= w(PDPHY_EN_CONTROL, 0);
	ok &= w(PDPHY_EN_CONTROL, 1);
	ok &= w(PDPHY_FRAME_FILTER, FRAME_FILTER_SOP_HR);
	ok &= w(PDPHY_RX_ACK, 0);                       /* (the receive buffer the PHY's) */
	printf("pd: PD PHY on (MSG_CONFIG %#04x -> %#04x, EN_CONTROL %#04x, FRAME_FILTER %#04x, RX_ACK %#04x)%s\n", cfg,
	    r(PDPHY_MSG_CONFIG), r(PDPHY_EN_CONTROL), r(PDPHY_FRAME_FILTER), r(PDPHY_RX_ACK), ok ? "" : ": a write FAILED");
	phy_on = ok;
	return ok;
}

/* a received message: its size, the buffer, given back; false if there was none */
static bool
phy_rx(struct pd_msg *m)
{
	uint8_t buf[32] = { 0 }, size_reg = r(PDPHY_RX_SIZE), status = r(PDPHY_RX_STATUS);
	unsigned size = (unsigned)size_reg + 1;

	if (size_reg == 0xff || size < 2 || size > 30) {
		printf("pd: a received message of %u bytes (RX_SIZE %#04x, RX_STATUS %#04x): dropped\n", size, size_reg, status);
		(void)w(PDPHY_RX_ACK, 0);
		return false;
	}
	for (unsigned at = 0; at < size; at += 8) {
		unsigned n = size - at < 8 ? size - at : 8;

		(void)hakios_otg_pdphy_read((uint8_t)(PDPHY_RX_BUF + at), buf + at, n);
	}
	(void)w(PDPHY_RX_ACK, 0);
	m->header = (uint16_t)(buf[0] | buf[1] << 8);
	for (unsigned i = 0; i < 7; i++) {
		m->obj[i] = i * 4 + 2 + 3 < size ? (uint32_t)buf[2 + 4 * i] | (uint32_t)buf[3 + 4 * i] << 8 |
		    (uint32_t)buf[4 + 4 * i] << 16 | (uint32_t)buf[5 + 4 * i] << 24 : 0;
	}
	if ((unsigned)(2 + 4 * PD_HDR_COUNT(m->header)) != size) {
		printf("pd: a message of %u bytes whose header says %u objects (RX_STATUS %#04x)\n", size, PD_HDR_COUNT(m->header),
		    status);
	}
	rx_count++;
	return true;
}

static void
pd_thread(__unused void *parameter, __unused wait_result_t result)
{
	bool said_waiting = false;

	pd_pe_init(&pe, &ops, NULL);
	printf("pd: usb_pd=1: a charging USB-C hub on the port is asked for 5 V and the host role (PD 2.0, the PM8150B PD "
	    "PHY); only after the port has been free once\n");
	while (!pd_stopping) {
		int sink = hakios_otg_typec_sink();

		if (sink != 1 || !hakios_otg_dual_role()) {
			if (phy_on) {
				pd_pe_detach(&pe);
				phy_stop();
				pd_dfp = false;
				printf("pd: detached: the PD PHY off (%llu messages in, %llu out)\n", (unsigned long long)rx_count,
				    (unsigned long long)tx_count);
			}
			if (sink == 1 && !said_waiting) {
				said_waiting = true;
				printf("pd: a source on the port, but the port has not been free yet (the loader's cable?): no PD\n");
			}
			delay_for_interval(100, NSEC_PER_MSEC);
			continue;
		}
		if (!phy_on) {
			said_raw = 0;
			if (!phy_start()) {
				delay_for_interval(1000, NSEC_PER_MSEC);
				continue;
			}
			pd_pe_attach(&pe, now_ms());
		}
		polls++;
		uint8_t latched = r(PDPHY_INT_LATCHED_STS), ack = r(PDPHY_RX_ACK);

		if (latched != 0 && latched != 0xff) {
			(void)w(PDPHY_INT_LATCHED_CLR, latched);
		}
		if (said_raw < 8 && ((latched != 0 && latched != 0xff) || ack != 0)) {
			said_raw++;
			printf("pd: poll %llu: latched %#04x, RX_ACK %#04x\n", (unsigned long long)polls, latched, ack);
		}
		if (latched != 0xff) {
			if (latched & IRQ_SIG_RX) {
				/* (as Linux's reset work: transmit off, the filter off and on again) */
				(void)w(PDPHY_TX_CONTROL, 0);
				(void)w(PDPHY_FRAME_FILTER, 0);
				(void)w(PDPHY_FRAME_FILTER, FRAME_FILTER_SOP_HR);
				pd_pe_hard_reset_rx(&pe, now_ms());
			}
			if (latched & IRQ_MSG_TX) {
				pd_pe_tx_done(&pe, PD_TX_OK, now_ms());
			} else if (latched & IRQ_MSG_TX_FAILED) {
				pd_pe_tx_done(&pe, PD_TX_FAILED, now_ms());
			} else if (latched & IRQ_MSG_TX_DISCARDED) {
				pd_pe_tx_done(&pe, PD_TX_DISCARDED, now_ms());
			}
			if (latched & IRQ_MSG_RX_DISCARDED) {
				printf("pd: the PHY discarded a received message (the buffer was not given back in time)\n");
			}
		}
		if ((ack != 0 && ack != 0xff) || (latched != 0xff && (latched & IRQ_MSG_RX))) {
			struct pd_msg m;

			if (phy_rx(&m)) {
				pd_pe_rx(&pe, &m, now_ms());
			}
		}
		pd_pe_tick(&pe, now_ms());
		delay_for_interval(1, NSEC_PER_MSEC);
	}
	thread_terminate(current_thread());
}

bool
hakios_pd_host(void)
{
	return pd_wanted && pd_dfp;
}

/* (hakios.otg.c, usb_pd=1 with the PD PHY's channel ours to write) */
void
hakios_pd_start(void)
{
	thread_t thread;

	if (pd_wanted) {
		return;
	}
	pd_wanted = true;
	if (kernel_thread_start(pd_thread, NULL, &thread) == KERN_SUCCESS) {
		thread_set_thread_name(thread, "pd:pd_thread");
		thread_deallocate(thread);
	}
}

/* (at the run's end, interrupts off, the other processors stopped: no waiting here) the PHY off, as found */
void
hakios_pd_stop(void)
{
	pd_stopping = true;
	if (pd_wanted) {
		phy_stop();
		printf("pd: at the run's end: the PD PHY off (%llu messages in, %llu out, %u caps, %u requests, %u hard resets)\n",
		    (unsigned long long)rx_count, (unsigned long long)tx_count, pe.caps_seen, pe.requests, pe.hard_resets_seen);
	}
}
