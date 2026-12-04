/*
 * sys/hakios.nfc.h -- /dev/hakios-nfc, the NFC chip's reader for programs (bsd/dev/hakios.nfc.c, boot-arg nfc=2).
 * Shared by the kernel and the programs that use it (work/ios-nfcreader). One opener at a time.
 *
 *   HAKIOS_NFC_WAIT     the RF field on, polling for the technologies asked; returns once a card is activated (its
 *                       identity in `card'), or ETIMEDOUT (the field off again)
 *   HAKIOS_NFC_XFER     one command to the activated card, its answer back: ISO-DEP an APDU (the answer with SW1
 *                       SW2); FeliCa a command from its code on (the driver adds the length byte, takes it and the
 *                       chip's status byte off the answer). ENXIO: the card has left; EIO: an RF error (`status')
 *   HAKIOS_NFC_RELEASE  the card let go and the field off
 *
 * Read-only by design of its users; the driver itself passes what it is given (no card emulation, no NFCEE).
 */
#ifndef _SYS_HAKIOS_NFC_H_
#define _SYS_HAKIOS_NFC_H_

#include <stdint.h>
#include <sys/ioccom.h>

/* the technologies (the same bits as work/ios-nfcreader/src/card.h's enum nfc_tech) */
#define HAKIOS_NFC_ISO_DEP_A    0x1u
#define HAKIOS_NFC_ISO_DEP_B    0x2u
#define HAKIOS_NFC_FELICA       0x4u

#define HAKIOS_NFC_MAX          512     /* the most one command or answer may be */

struct hakios_nfc_card {
	uint32_t tech;                  /* one of the bits above */
	uint8_t protocol;               /* NCI: 0x04 ISO-DEP, 0x03 T3T (FeliCa) */
	uint8_t interface;              /* NCI: 0x02 ISO-DEP, 0x01 Frame */
	uint8_t bit_rate;               /* NFC-F: 1 = 212, 2 = 424 kbit/s */
	uint8_t reserved;
	uint32_t id_length;
	uint8_t id[10];                 /* NFC-A: NFCID1 (4, 7 or 10); NFC-B: the PUPI (4); FeliCa: the IDm (8) */
	uint8_t pmm[8];                 /* FeliCa: the PMm */
	uint16_t sens_res;              /* NFC-A: SENS_RES (ATQA) */
	uint8_t sel_res;                /* NFC-A: SEL_RES (SAK) */
	uint8_t reserved2;
	uint32_t params_length;
	uint8_t params[64];             /* NFC-A ISO-DEP: the ATS; NFC-B: the ATTRIB answer; FeliCa: SENSF_RES */
};

struct hakios_nfc_wait {
	uint32_t timeout_ms;            /* how long to poll (at most 60000) */
	uint32_t techs;                 /* which to poll for (0: all three) */
	struct hakios_nfc_card card;    /* out */
};

struct hakios_nfc_xfer {
	uint32_t timeout_ms;            /* how long to wait for the answer (0: 2000) */
	uint32_t command_length;
	uint32_t answer_length;         /* out */
	uint32_t status;                /* out: the chip's NCI status when EIO */
	uint8_t command[HAKIOS_NFC_MAX];
	uint8_t answer[HAKIOS_NFC_MAX]; /* out */
};

#define HAKIOS_NFC_WAIT         _IOWR('N', 1, struct hakios_nfc_wait)
#define HAKIOS_NFC_XFER         _IOWR('N', 2, struct hakios_nfc_xfer)
#define HAKIOS_NFC_RELEASE      _IO('N', 3)

#endif
