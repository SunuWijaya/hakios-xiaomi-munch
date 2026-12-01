/* ------------------------------------------------------------------------ */
/* The system image as an Android DSU image ("oem dsu")                     */
/*
 * Included by loader.c, after fb_reply(). (2026-12-01) From upstream HakiOS `common`'s loader
 * (arch/arm64/boot/src/dsu_extents.c, dsu_place.c, dsu.c), for the Redmi K40, reading only.
 *
 * Android's Dynamic System Updates keep an installed image in userdata as a pinned file, written
 * beneath the metadata encryption: libfiemap maps it with dm-linear onto the raw partition and
 * writes it through that, so on the storage it is plaintext -- which is what a file of userdata
 * (darwinfile.c) is not on this phone, whose userdata is encrypted block by block (dm-default-key).
 * Where the image lies, libfiemap writes down in /metadata/gsi/dsu/<slot>/lp_metadata: a liblp
 * geometry block (4 KB) followed by a metadata header and tables whose one partition, "system_gsi",
 * lists the extents in 512-byte sectors of userdata. /metadata is not encrypted; this loader has no
 * ext4 reader and does not need one: the file is small, and its blocks are found by their magic in
 * the raw partition.
 *
 *   "oem dsu"          say what was found (read only)
 *   "oem dsu load N"   read the first N bytes (hex) of system_gsi into the resident area: the image the
 *                      kernel mounts as /dev/md0, as "oem ramdisk" and a download of N bytes over USB
 *                      would have put it there -- without the 90 s of USB, and without a partition of
 *                      this port's own (nothing of Android's moves; gsi_tool wipe takes the image away)
 * Nothing here writes to the storage (upstream's "oem dsu patch" is not taken over).
 */

/* the block device of the GPT partition named `name` (ASCII), or NULL -- as find_log_partition() looks */
static efi_block_io *
partition_named(const char *name)
{
	static const efi_guid part_guid = EFI_PARTITION_INFO_GUID;
	static const efi_guid blk_guid = EFI_BLOCK_IO_GUID;
	efi_handle *handles;
	uint64_t count;

	if (EFI_ERROR(BS->locate_handle_buffer(ByProtocol, &part_guid, NULL, &count, &handles))) {
		return NULL;
	}
	for (uint64_t i = 0; i < count; i++) {
		efi_partition_info *info;
		efi_block_io *bio;
		unsigned k = 0;

		if (EFI_ERROR(BS->handle_protocol(handles[i], &part_guid, (void **)&info)) || info->type != 2) {
			continue;
		}
		while (name[k] != 0 && info->name[k] == (char16)(uint8_t)name[k]) {
			k++;
		}
		if (name[k] == 0 && info->name[k] == 0 &&
		    !EFI_ERROR(BS->handle_protocol(handles[i], &blk_guid, (void **)&bio))) {
			return bio;
		}
	}
	return NULL;
}

#include "dsu_place.c"

static void
dsu_command(char *cmd)
{
	efi_block_io *data;
	struct payload_info pi;
	uint64_t want = 0, got = 0, t0;
	uint8_t *dest;

	log_len = 0;
	if (!dsu_find(&data)) {
		fb_reply("FAIL", "no DSU image (see oem log)");
		return;
	}
	if (!starts_with(cmd, "oem dsu load ")) {
		fb_reply("OKAY", "");
		return;
	}
	want = parse_number(cmd + 13, 16);
	parse_payload(&pi, 0);
	if (want == 0 || want > dsu_bytes || !choose_window(&pi) || win_size <= RESIDENT_RD_OFFSET + RESIDENT_RD_RESERVE ||
	    want > win_size - RESIDENT_RD_OFFSET - RESIDENT_RD_RESERVE) {
		fb_reply("FAIL", "bad size or no memory window");
		return;
	}
	dest = (uint8_t *)(win_base + RESIDENT_RD_OFFSET);
	resident_rd_size = 0;
	t0 = READ_SYSREG(CNTVCT_EL0);
	for (unsigned x = 0; x < dsu_extents && got < want; x++) {
		uint64_t bs = data->media->block_size, start = dsu_extent[x].sector * 512, left = dsu_extent[x].count * 512;

		if (bs == 0 || start % bs || left % bs) {
			fb_reply("FAIL", "extent not block aligned");
			return;
		}
		while (left > 0 && got < want) {
			uint64_t n = left < (8u << 20) ? left : (8u << 20);

			if (want - got < n) {
				n = (want - got + bs - 1) / bs * bs;
			}
			if (EFI_ERROR(data->read_blocks(data, data->media->media_id, start / bs, n, dest + got))) {
				print("dsu: read failed at sector %x\n", start / 512);
				fb_reply("FAIL", "read failed");
				return;
			}
			start += n;
			left -= n;
			got += n;
		}
	}
	resident_rd_size = want;
	SAY("dsu: %d bytes of system_gsi read into the resident area (%x) in %d ms\n", want, win_base + RESIDENT_RD_OFFSET,
	    (READ_SYSREG(CNTVCT_EL0) - t0) / (READ_SYSREG(CNTFRQ_EL0) / 1000));
	fb_reply("OKAY", "");
}
