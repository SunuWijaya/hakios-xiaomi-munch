/*
 * USB host mode for the Redmi K40 (otg=3, hakios.otg.c): the DWC3 as an xHCI, driven by libpayload's USB stack
 * (hakios.lp.*.c, coreboot, BSD-3), in a thread of its own that polls -- the controller's interrupt stays masked, as
 * in device mode (hakios.usb.c). A keyboard or a mouse on it is hakios.usbhid.c's. (2026-12-01)
 *
 * Only with the controller lent by the loader (usb=2 on its command line: it then stops its own link and adds
 * usbfree=1), and then hakios.usb.c leaves it to this file (no serial port of the kernel's this run). The port gives
 * power by itself once otg=2's dual role finds a device (the PMIC's Type-C hardware switches the 5 V).
 *
 * Here: libpayload's environment (hakios.lp.h): kernel memory for its structures and a DMA pool for what the
 * controller reads and writes -- 2 MB, physically contiguous, below 4 GB (libpayload's rings carry 32-bit pointers),
 * mapped write-combining so that neither side needs a cache operation; the USB controller's SMMU stream is left
 * untranslated by the firmware, so the controller gets physical addresses. Then the controller into host mode:
 * the device side stopped (DCTL.RUN_STOP, it should be already), GCTL's port capability to host, the Qualcomm
 * wrapper's VBUS override off (dwc3-qcom keeps it for device mode only). At the run's end (hakios_usbhost_quiesce(),
 * from loader_return() before hakios_usb_quiesce()): the xHCI halted, GCTL back to device and the wrapper as found,
 * and the loader, which lent the controller, starts its own link again from scratch.
 *
 * Boot-args: otg=3 (with usb=2); otg_debug=1 has libpayload say what it does; otg_poll_us=N the polling interval
 * (default 2000).
 */
#include <stdarg.h>
#include <kern/clock.h>
#include <kern/kalloc.h>
#include <kern/thread.h>
#include <libkern/libkern.h>
#include <mach/mach_types.h>
#include <mach/vm_param.h>
#include <machine/machine_routines.h>
#include <pexpert/pexpert.h>
#include <vm/memory_types.h>
#include <vm/vm_kern.h>
#include <sys/systm.h>

#include "hakios.lp.usb.h"

extern vm_offset_t ml_io_map(vm_offset_t phys_addr, vm_size_t size);
extern uint64_t kvtophys(vm_offset_t va);
extern vm_offset_t ml_io_map_unmappable(vm_offset_t phys_addr, vm_size_t size, unsigned int flags);
extern kern_return_t thread_terminate(thread_t thread);
extern void loader_log_putc(char c);
extern void thread_set_thread_name(thread_t thread, const char *name);

int hakios_usbhost_start(void);
void hakios_usbhost_quiesce(void);
void hakios_usbhost_counts(uint64_t *reports, uint64_t *keys, uint64_t *moves);

unsigned lp_debugging;
static volatile bool leaving;

/* every line into the loader's log as well, and to the console while it may be written (not at the run's end) */
void
lp_say(const char *format, ...)
{
	char line[300];
	va_list list;

	va_start(list, format);
	vsnprintf(line, sizeof(line), format, list);
	va_end(list);
	for (const char *c = line; *c != 0; c++) {
		loader_log_putc(*c);
	}
	if (!leaving && ml_get_interrupts_enabled()) {
		printf("%s", line);
	}
}

/* ---- memory: kernel memory for structures, the pool for what the controller touches ------------------------------ */

void *
lp_malloc(size_t size)
{
	uint64_t *block = kalloc_data(size + 16, Z_WAITOK | Z_ZERO);

	if (block == NULL) {
		return NULL;
	}
	block[0] = size;
	return block + 2;
}

void *
lp_calloc(size_t count, size_t size)
{
	return count != 0 && size > SIZE_MAX / count ? NULL : lp_malloc(count * size);
}

#define POOL_BYTES              (2u << 20)
#define GRANULE                 64u
#define GRANULES                (POOL_BYTES / GRANULE)

static vm_offset_t pool_va;
static uint64_t pool_pa;
static uint8_t pool_used[GRANULES / 8];
static uint16_t pool_run[GRANULES];             /* at a block's first granule: how many it has */
static uint32_t pool_peak;

static bool
in_pool(const volatile void *pointer)
{
	return pool_va != 0 && (vm_offset_t)pointer >= pool_va && (vm_offset_t)pointer < pool_va + POOL_BYTES;
}

static bool
granule_used(uint32_t g)
{
	return pool_used[g / 8] & (1u << (g % 8));
}

static void
granules_mark(uint32_t first, uint32_t count, bool used)
{
	for (uint32_t g = first; g < first + count; g++) {
		if (used) {
			pool_used[g / 8] |= (uint8_t)(1u << (g % 8));
		} else {
			pool_used[g / 8] &= (uint8_t)~(1u << (g % 8));
		}
	}
}

void *
lp_dma_memalign(size_t align, size_t size)
{
	uint32_t count = (uint32_t)((size + GRANULE - 1) / GRANULE), step;

	if (pool_va == 0 || size == 0 || size > POOL_BYTES || count > UINT16_MAX) {
		return NULL;
	}
	align = align < GRANULE ? GRANULE : align;
	if (align & (align - 1)) {
		return NULL;
	}
	/* (aligned as the controller sees it, by the physical address; the pool begins on a page) */
	step = (uint32_t)(align / GRANULE);
	for (uint32_t first = (uint32_t)(((pool_pa + align - 1) & ~(uint64_t)(align - 1)) - pool_pa) / GRANULE;
	    first + count <= GRANULES; first += step) {
		uint32_t g = first;

		while (g < first + count && !granule_used(g)) {
			g++;
		}
		if (g == first + count) {
			granules_mark(first, count, true);
			pool_run[first] = (uint16_t)count;
			if (first + count > pool_peak) {
				pool_peak = first + count;
			}
			memset((void *)(pool_va + (vm_offset_t)first * GRANULE), 0, (size_t)count * GRANULE);
			return (void *)(pool_va + (vm_offset_t)first * GRANULE);
		}
	}
	lp_say("usbhost: the DMA pool has no %lu bytes aligned to %lu left\n", (unsigned long)size, (unsigned long)align);
	return NULL;
}

void
lp_free(void *pointer)
{
	if (pointer == NULL) {
		return;
	}
	if (in_pool(pointer)) {
		uint32_t first = (uint32_t)(((vm_offset_t)pointer - pool_va) / GRANULE);

		if (pool_run[first] != 0) {
			granules_mark(first, pool_run[first], false);
			pool_run[first] = 0;
		}
		return;
	}
	uint64_t *block = (uint64_t *)pointer - 2;

	kfree_data(block, block[0] + 16);
}

int
lp_dma_coherent(const void *pointer)
{
	return in_pool(pointer);
}

uintptr_t
lp_virt_to_phys(const volatile void *pointer)
{
	static unsigned said;

	if (in_pool(pointer)) {
		return (uintptr_t)(pool_pa + ((vm_offset_t)pointer - pool_va));
	}
	if (said++ < 4) {
		lp_say("usbhost: an address outside the DMA pool asked for the controller (%p): 0 given\n", pointer);
	}
	return 0;
}

void *
lp_phys_to_virt(uintptr_t address)
{
	if (pool_va != 0 && address >= pool_pa && address < pool_pa + POOL_BYTES) {
		return (void *)(pool_va + (vm_offset_t)(address - pool_pa));
	}
	return (void *)address;         /* (the controller's registers: already their virtual address) */
}

static bool
pool_init(void)
{
	vm_offset_t cached = 0;

	if (kmem_alloc_contig(kernel_map, &cached, POOL_BYTES, 0, (ppnum_t)(atop(0x100000000ULL) - 1), 0,
	    KMA_KOBJECT | KMA_ZERO | KMA_DATA, VM_KERN_MEMORY_IOKIT) != KERN_SUCCESS) {
		lp_say("usbhost: no %u KB of memory in one piece below 4 GB\n", POOL_BYTES >> 10);
		return false;
	}
	pool_pa = kvtophys(cached);
	if (pool_pa == 0 || pool_pa + POOL_BYTES > 0x100000000ULL) {
		lp_say("usbhost: the DMA pool is at %#llx, not below 4 GB\n", (unsigned long long)pool_pa);
		return false;
	}
	for (vm_offset_t line = cached; line < cached + POOL_BYTES; line += 64) {
		__asm__ volatile ("dc civac, %0" : : "r" (line));
	}
	__asm__ volatile ("dsb sy" ::: "memory");
	if ((pool_va = ml_io_map_unmappable((vm_offset_t)pool_pa, POOL_BYTES, VM_WIMG_WCOMB)) == 0) {
		lp_say("usbhost: the DMA pool could not be mapped uncached\n");
		return false;
	}
	lp_say("usbhost: DMA pool: %u KB at %#llx, write-combining\n", POOL_BYTES >> 10, (unsigned long long)pool_pa);
	return true;
}

/* ---- what libpayload asks the platform (no quirks known here; no generic driver) ---------------------------------- */

u32
usb_quirk_check(__unused u16 vendor, __unused u16 device)
{
	return USB_QUIRK_NONE;
}

u32
pci_quirk_check(__unused pcidev_t controller)
{
	return USB_QUIRK_NONE;
}

int
usb_interface_check(__unused u16 vendor, __unused u16 device)
{
	return -1;              /* (not a known device: the first interface, as libpayload does) */
}

void
usb_poll_prepare(void)
{
}

void
usb_generic_create(usbdev_t *dev)
{
	lp_say("usbhost: device %d (%04x:%04x) has no driver here\n", dev->address,
	    dev->descriptor ? dev->descriptor->idVendor : 0, dev->descriptor ? dev->descriptor->idProduct : 0);
}

void
usb_generic_remove(__unused usbdev_t *dev)
{
}

void
usb_msc_init(usbdev_t *dev)
{
	usb_generic_init(dev);
}

/* ---- the controller ------------------------------------------------------------------------------------------------- */

#define GCC_BASE                0x00100000ull
#define GCC_USB30_PRIM_GDSCR    0xf004
#define GCC_USB30_PRIM_MASTER   0xf010
#define GCC_USB30_PRIM_SLEEP    0xf018
#define DWC3_BASE               0x0a600000ull
#define DWC3_GCTL               0xc110
#define GCTL_PRTCAP_MASK        (3u << 12)
#define GCTL_PRTCAP_HOST        (1u << 12)
#define GCTL_PRTCAP_DEVICE      (2u << 12)
#define DWC3_GSNPSID            0xc120
#define DWC3_DCTL               0xc704
#define DCTL_RUN_STOP           (1u << 31)
#define DWC3_DSTS               0xc70c
#define DSTS_DEVCTRLHLT         (1u << 22)
#define QSCRATCH_HS_PHY_CTRL    0xf8810         /* [20] UTMI_OTG_VBUS_VALID, [28] SW_SESSVLD_SEL */
#define HS_PHY_VBUS_OVERRIDE    ((1u << 20) | (1u << 28))
#define QSCRATCH_SS_PHY_CTRL    0xf8830         /* [24] LANE0_PWR_PRESENT */
#define SS_PHY_PWR_PRESENT      (1u << 24)
#define XHCI_USBCMD_OFFSET      0x00            /* (after CAPLENGTH) */
#define XHCI_USBSTS_OFFSET      0x04

static vm_offset_t gcc, dwc;
static uint32_t gctl_found, hs_found, ss_found;
static bool host_on;
static hci_t *host;
static uint32_t poll_us = 2000;
static uint64_t polls;

static inline uint32_t
rd(vm_offset_t address)
{
	uint32_t value = *(volatile uint32_t *)address;

	__asm__ volatile ("dmb oshld" ::: "memory");
	return value;
}

static inline void
wr(vm_offset_t address, uint32_t value)
{
	*(volatile uint32_t *)address = value;
	__asm__ volatile ("dsb osh" ::: "memory");
}

static bool
dwc_readable(void)
{
	return gcc != 0 && dwc != 0 && (rd(gcc + GCC_USB30_PRIM_GDSCR) & (1u << 31)) &&
	       !(rd(gcc + GCC_USB30_PRIM_MASTER) & (1u << 31)) && !(rd(gcc + GCC_USB30_PRIM_SLEEP) & (1u << 31));
}

/* a register's bits waited for, up to `us' microseconds, by spinning (also with interrupts off) */
static bool
wait_bits(vm_offset_t reg, uint32_t mask, uint32_t want, uint32_t us)
{
	uint64_t start = mach_absolute_time(), interval;

	nanoseconds_to_absolutetime((uint64_t)us * NSEC_PER_USEC, &interval);
	while ((rd(reg) & mask) != want) {
		if (mach_absolute_time() - start > interval) {
			return false;
		}
	}
	return true;
}

static void
host_thread(__unused void *parameter, __unused wait_result_t result)
{
	uint64_t said_at = 0, now, minute;

	nanoseconds_to_absolutetime(60ull * NSEC_PER_SEC, &minute);
	host = xhci_init((unsigned long)dwc);
	if (host == NULL) {
		lp_say("usbhost: the xHCI did not start (libpayload's xhci_init): host mode given up\n");
		wr(dwc + DWC3_GCTL, gctl_found);
		wr(dwc + QSCRATCH_HS_PHY_CTRL, hs_found);
		wr(dwc + QSCRATCH_SS_PHY_CTRL, ss_found);
		host_on = false;
		thread_terminate(current_thread());
		return;
	}
	lp_say("usbhost: the xHCI runs; polling every %u us for devices and their reports\n", poll_us);
	while (!leaving) {
		usb_poll();
		polls++;
		now = mach_absolute_time();
		if (now - said_at > 5 * minute) {
			uint64_t reports = 0, keys = 0, moves = 0;

			hakios_usbhost_counts(&reports, &keys, &moves);
			said_at = now;
			lp_say("usbhost: %llu polls; %llu reports, %llu keys, %llu pointer reports so far; DMA pool used up to "
			    "%u KB\n", (unsigned long long)polls, (unsigned long long)reports, (unsigned long long)keys,
			    (unsigned long long)moves, (pool_peak * GRANULE) >> 10);
		}
		delay((int)poll_us);
	}
	thread_terminate(current_thread());
}

/* otg=3: the controller into host mode and the stack started (in a thread of its own); 0 if it is running */
int
hakios_usbhost_start(void)
{
	uint32_t lent = 0, id;
	thread_t thread;

	PE_parse_boot_argn("otg_debug", &lp_debugging, sizeof(lp_debugging));
	PE_parse_boot_argn("otg_poll_us", &poll_us, sizeof(poll_us));
	poll_us = poll_us < 500 ? 500 : poll_us > 20000 ? 20000 : poll_us;
	if (!PE_parse_boot_argn("usbfree", &lent, sizeof(lent)) || lent != 1) {
		lp_say("usbhost: the loader has not lent the USB controller (usb=2 on its command line): no host mode\n");
		return -1;
	}
	gcc = ml_io_map(GCC_BASE, 0x10000 + 0xf000);
	dwc = ml_io_map(DWC3_BASE, 0x100000);
	if (!dwc_readable()) {
		lp_say("usbhost: the controller's power or clocks are off: no host mode\n");
		return -1;
	}
	id = rd(dwc + DWC3_GSNPSID);
	if ((id & 0xffff0000u) != 0x55330000u && (id & 0xffff0000u) != 0x33310000u) {
		lp_say("usbhost: GSNPSID %#x is no DWC3 this knows: no host mode\n", id);
		return -1;
	}
	if (!pool_init()) {
		return -1;
	}
	gctl_found = rd(dwc + DWC3_GCTL);
	hs_found = rd(dwc + QSCRATCH_HS_PHY_CTRL);
	ss_found = rd(dwc + QSCRATCH_SS_PHY_CTRL);
	if (rd(dwc + DWC3_DCTL) & DCTL_RUN_STOP) {
		wr(dwc + DWC3_DCTL, rd(dwc + DWC3_DCTL) & ~DCTL_RUN_STOP);
		if (!wait_bits(dwc + DWC3_DSTS, DSTS_DEVCTRLHLT, DSTS_DEVCTRLHLT, 100000)) {
			lp_say("usbhost: the device side did not halt: no host mode\n");
			return -1;
		}
	}
	wr(dwc + DWC3_GCTL, (gctl_found & ~GCTL_PRTCAP_MASK) | GCTL_PRTCAP_HOST);
	wr(dwc + QSCRATCH_HS_PHY_CTRL, hs_found & ~HS_PHY_VBUS_OVERRIDE);
	wr(dwc + QSCRATCH_SS_PHY_CTRL, ss_found & ~SS_PHY_PWR_PRESENT);
	host_on = true;
	delay(10000);
	lp_say("usbhost: GCTL %#x -> %#x (host), HS_PHY_CTRL %#x -> %#x, SS_PHY_CTRL %#x -> %#x; xHCI CAPLENGTH %#x\n",
	    gctl_found, rd(dwc + DWC3_GCTL), hs_found, rd(dwc + QSCRATCH_HS_PHY_CTRL), ss_found,
	    rd(dwc + QSCRATCH_SS_PHY_CTRL), rd(dwc) & 0xff);
	if (kernel_thread_start(host_thread, NULL, &thread) != KERN_SUCCESS) {
		lp_say("usbhost: no thread\n");
		return -1;
	}
	thread_set_thread_name(thread, "otg:usbhost");
	thread_deallocate(thread);
	return 0;
}

/* At the run's end (interrupts off, the other processors stopped): the xHCI halted, the controller as it was found. */
void
hakios_usbhost_quiesce(void)
{
	uint64_t reports = 0, keys = 0, moves = 0;

	if (!host_on) {
		return;
	}
	leaving = true;
	hakios_usbhost_counts(&reports, &keys, &moves);
	if (dwc_readable()) {
		uint32_t caplength = rd(dwc) & 0xff;

		if (caplength != 0 && caplength != 0xff) {
			wr(dwc + caplength + XHCI_USBCMD_OFFSET, rd(dwc + caplength + XHCI_USBCMD_OFFSET) & ~1u);   /* RS */
			if (!wait_bits(dwc + caplength + XHCI_USBSTS_OFFSET, 1u, 1u, 20000)) {                       /* HCH */
				lp_say("usbhost: the xHCI did not halt in 20 ms\n");
			}
		}
		wr(dwc + DWC3_GCTL, gctl_found);
		wr(dwc + QSCRATCH_HS_PHY_CTRL, hs_found);
		wr(dwc + QSCRATCH_SS_PHY_CTRL, ss_found);
	}
	lp_say("usbhost: at the run's end: %llu polls, %llu reports (%llu keys, %llu pointer reports); the controller "
	    "back as found (GCTL %#x)\n", (unsigned long long)polls, (unsigned long long)reports, (unsigned long long)keys,
	    (unsigned long long)moves, gctl_found);
}

void
usb_nop_init(usbdev_t *dev)
{
	dev->descriptor = dev->descriptor;      /* (libpayload's do-nothing driver entry: a device already set up) */
}
