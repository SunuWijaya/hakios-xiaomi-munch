/*
 * HakiOS (the K40, 2026-12-02): file systems built into the kernel that Apple ships as kernel extensions and that
 * register themselves from their extension's start routine -- NTFS (bsd/ntfs, Apple's ntfs-168): its start sets up
 * its locks, its debug output, its default security descriptors and its inode hash, then vfs_fsadd(). Built in, it is
 * started here, once, from bsd_init() after the VFS is up (where the kext loader would have started it later). HFS+
 * and FAT (bsd/hfs, bsd/msdosfs) need nothing of the kind: they are entries of bsd/vfs/vfs_conf.c's static table.
 * exFAT (this port's own, read only: hakios.exfat.c) registers the same way NTFS does.
 */
#include <sys/types.h>
#include <sys/systm.h>
#include <mach/kmod.h>

#if NTFS
extern kern_return_t ntfs_module_start(kmod_info_t *ki, void *data);
#endif
extern void hakios_exfat_register(void);

void hakios_fs_init(void);

void
hakios_fs_init(void)
{
	hakios_exfat_register();
#if NTFS
	kern_return_t kr = ntfs_module_start(NULL, NULL);

	if (kr != KERN_SUCCESS) {
		printf("hakios.fs: NTFS did not start (%d)\n", kr);
	}
#endif
}
