/*
 * HakiOS (the K40, 2026-12-02): the file systems of a USB disk, built into the kernel, started at boot only with
 * usbmsc=1 (the USB disk driver's own switch: without it no disk ever shows, and none of this code runs).
 *
 * FAT12/16/32 (bsd/msdosfs, Apple's msdosfs-788.100.31) and NTFS (bsd/ntfs, Apple's ntfs-168) are Apple's kernel
 * extensions; each registers itself from its start routine -- msdosfs: vfs_fsadd(), whose vfs_init makes its locks
 * and node hash; NTFS: its locks, debug output, default security descriptors and inode hash, then vfs_fsadd(). Built
 * in, they are started here, once, from bsd_init() after the VFS is up (where the kext loader would have started
 * them later). exFAT (the port's own, read only: hakios.exfat.c) registers the same way. HFS+ is different: the flash's
 * data volume, an entry of bsd/vfs/vfs_conf.c's static table.
 */
#include <sys/types.h>
#include <sys/systm.h>
#include <mach/kmod.h>
#include <pexpert/pexpert.h>

#if MSDOSFS
extern int msdosfs_module_start(kmod_info_t *ki, void *data);
#endif
#if NTFS
extern kern_return_t ntfs_module_start(kmod_info_t *ki, void *data);
#endif
extern void hakios_exfat_register(void);

void hakios_fs_init(void);

void
hakios_fs_init(void)
{
	int usbmsc = 0;
	kern_return_t kr;

	if (!PE_parse_boot_argn("usbmsc", &usbmsc, sizeof(usbmsc)) || usbmsc != 1) {
		return;
	}
#if MSDOSFS
	if ((kr = msdosfs_module_start(NULL, NULL)) != KERN_SUCCESS) {
		printf("hakios.fs: FAT (msdosfs) did not start (%d)\n", kr);
	}
#endif
#if NTFS
	if ((kr = ntfs_module_start(NULL, NULL)) != KERN_SUCCESS) {
		printf("hakios.fs: NTFS did not start (%d)\n", kr);
	}
#endif
	hakios_exfat_register();
	printf("hakios.fs: USB disk file systems: msdos, ntfs, exfat (usbmsc=1)\n");
}
