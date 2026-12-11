
/*
 * CowiOS (local patch 1999): mark the booted A/B slot successful, as Android's boot control
 * service does once the system is up. Google's ABL takes a retry from the active slot at every
 * normal power-on and gives up on it when the retries run out; iOS never said "successful", so
 * after a few power-ons the phone stopped booting without the PC.
 *
 * Boot-arg cowslot: 0 (default) nothing; 1 read and log only (what it would change);
 * 2 write. Only LUN 0's GPT (boot_a/boot_b/userdata live there; xbl/abl are on other LUNs).
 * Checked first: "EFI PART", header CRC, entries CRC, 128-byte entries. Changed: only the
 * QCOM A/B attribute bits of the ACTIVE boot_X entry (bit 54 successful set, bit 55 unbootable
 * cleared, bits 51-53 retry count set to 3, the maximum this ABL uses), in the primary and the backup GPT; both re-read
 * and compared after the write.
 */
#define COW_AB_ACTIVE           (1ULL << 50)
#define COW_AB_RETRY_SHIFT      51
#define COW_AB_RETRY_MASK       (7ULL << COW_AB_RETRY_SHIFT)
#define COW_AB_SUCCESS          (1ULL << 54)
#define COW_AB_UNBOOTABLE       (1ULL << 55)

static uint8_t cow_gpt_hdr[UFS_BLOCK], cow_gpt_ent[4 * UFS_BLOCK], cow_gpt_chk[4 * UFS_BLOCK];

static uint32_t
cow_crc32(const uint8_t *p, size_t n)
{
	uint32_t c = 0xffffffffu;
	while (n--) {
		c ^= *p++;
		for (int k = 0; k < 8; k++) {
			c = (c >> 1) ^ (0xedb88320u & (0u - (c & 1)));
		}
	}
	return ~c;
}

static int
cow_raw_read(uint64_t lba, uint32_t count, uint8_t *dst)
{
	int e = ufs_read_blocks(lba, count);
	if (!e) {
		memcpy(dst, (const void *)(su.dma + DMA_BOUNCE), count * UFS_BLOCK);
	}
	return e;
}

/* WRITE(10) of GPT blocks only: the caller has validated lba against the GPT it read. */
static int
cow_raw_write(uint64_t lba, uint32_t count, const uint8_t *src)
{
	if (lba == 0 || lba > UINT32_MAX || count == 0 || count > 4) {
		return EINVAL;
	}
	memcpy((void *)(su.dma + DMA_BOUNCE), src, count * UFS_BLOCK);
	uint8_t cdb[10] = {
		0x2a, 0,
		(uint8_t)(lba >> 24), (uint8_t)(lba >> 16), (uint8_t)(lba >> 8), (uint8_t)lba,
		0, (uint8_t)(count >> 8), (uint8_t)count, 0
	};
	return ufs_scsi(cdb, sizeof(cdb), count * UFS_BLOCK, true);
}

/* Validate the GPT header at lba (and its entries); fills cow_gpt_hdr/cow_gpt_ent. */
static int
cow_gpt_load(uint64_t lba, uint64_t *entlba, uint32_t *entblocks)
{
	int e = cow_raw_read(lba, 1, cow_gpt_hdr);
	if (e) {
		return e;
	}
	uint8_t *h = cow_gpt_hdr;
	uint32_t hsz, hcrc, nent, esz, ecrc;
	uint64_t my, el;
	memcpy(&hsz, h + 12, 4); memcpy(&hcrc, h + 16, 4); memcpy(&my, h + 24, 8);
	memcpy(&el, h + 72, 8); memcpy(&nent, h + 80, 4); memcpy(&esz, h + 84, 4); memcpy(&ecrc, h + 88, 4);
	if (memcmp(h, "EFI PART", 8) || hsz < 92 || hsz > UFS_BLOCK || my != lba || esz != 128 ||
	    nent == 0 || nent * esz > sizeof(cow_gpt_ent)) {
		printf("COW SLOT: GPT header at %llu not usable (size %u my %llu esz %u n %u)\n", lba, hsz, my, esz, nent);
		return ENXIO;
	}
	uint32_t z = 0;
	memcpy(h + 16, &z, 4);
	uint32_t c = cow_crc32(h, hsz);
	memcpy(h + 16, &hcrc, 4);
	if (c != hcrc) {
		printf("COW SLOT: GPT header at %llu CRC %08x != %08x\n", lba, c, hcrc);
		return EIO;
	}
	*entblocks = (nent * esz + UFS_BLOCK - 1) / UFS_BLOCK;
	*entlba = el;
	memset(cow_gpt_ent, 0, sizeof(cow_gpt_ent));
	e = cow_raw_read(el, *entblocks, cow_gpt_ent);
	if (e) {
		return e;
	}
	c = cow_crc32(cow_gpt_ent, nent * esz);
	if (c != ecrc) {
		printf("COW SLOT: GPT entries at %llu CRC %08x != %08x\n", el, c, ecrc);
		return EIO;
	}
	return 0;
}

/* Index of entry `want` in cow_gpt_ent, or -1. */
static int
cow_gpt_find(const char *want, uint32_t nent)
{
	for (uint32_t i = 0; i < nent; i++) {
		const uint8_t *e = cow_gpt_ent + i * 128;
		char name[37];
		unsigned c;
		for (c = 0; c < 36; c++) {
			uint16_t ch = (uint16_t)(e[56 + 2 * c] | e[57 + 2 * c] << 8);
			if (ch == 0 || ch > 0x7f) {
				break;
			}
			name[c] = (char)ch;
		}
		name[c] = 0;
		if (!strcmp(name, want)) {
			return (int)i;
		}
	}
	return -1;
}

/* One GPT copy (header at lba): mark the active boot slot. *changed = 1 if written. */
static int
cow_slot_one(uint64_t lba, int mode, const char *which, int *changed)
{
	uint64_t el;
	uint32_t eb, nent, hsz;
	int e = cow_gpt_load(lba, &el, &eb);
	if (e) {
		return e;
	}
	memcpy(&nent, cow_gpt_hdr + 80, 4);
	memcpy(&hsz, cow_gpt_hdr + 12, 4);
	int ia = cow_gpt_find("boot_a", nent), ib = cow_gpt_find("boot_b", nent);
	if (ia < 0 || ib < 0) {
		printf("COW SLOT: %s GPT has no boot_a/boot_b\n", which);
		return ENOENT;
	}
	uint64_t aa, ab;
	memcpy(&aa, cow_gpt_ent + ia * 128 + 48, 8);
	memcpy(&ab, cow_gpt_ent + ib * 128 + 48, 8);
	printf("COW SLOT: %s GPT (lba %llu): boot_a attr %016llx, boot_b attr %016llx\n", which, lba, aa, ab);
	int act = (aa & COW_AB_ACTIVE) ? ia : (ab & COW_AB_ACTIVE) ? ib : -1;
	if (act < 0 || ((aa & COW_AB_ACTIVE) && (ab & COW_AB_ACTIVE))) {
		printf("COW SLOT: no single active slot: nothing done\n");
		return ENOENT;
	}
	uint64_t old = act == ia ? aa : ab;
	uint64_t neu = (old & ~(COW_AB_UNBOOTABLE | COW_AB_RETRY_MASK)) | COW_AB_SUCCESS | (3ULL << COW_AB_RETRY_SHIFT);	/* this ABL: 3 retries (getvar slot-retry-count after set_active) */
	if (neu == old) {
		printf("COW SLOT: %s: boot_%c already marked successful\n", which, act == ia ? 'a' : 'b');
		return 0;
	}
	printf("COW SLOT: %s: boot_%c %016llx -> %016llx%s\n", which, act == ia ? 'a' : 'b', old, neu,
	    mode >= 2 ? "" : " (cowslot=1: not written)");
	if (mode < 2) {
		return 0;
	}
	memcpy(cow_gpt_ent + act * 128 + 48, &neu, 8);
	uint32_t ecrc = cow_crc32(cow_gpt_ent, nent * 128), z = 0, hcrc;
	memcpy(cow_gpt_hdr + 88, &ecrc, 4);
	memcpy(cow_gpt_hdr + 16, &z, 4);
	hcrc = cow_crc32(cow_gpt_hdr, hsz);
	memcpy(cow_gpt_hdr + 16, &hcrc, 4);
	if ((e = cow_raw_write(el, eb, cow_gpt_ent)) || (e = cow_raw_write(lba, 1, cow_gpt_hdr))) {
		printf("COW SLOT: %s: WRITE FAILED %d\n", which, e);
		return e;
	}
	ufs_sync_cache();
	/* re-read both and compare */
	if ((e = cow_raw_read(el, eb, cow_gpt_chk)) || memcmp(cow_gpt_chk, cow_gpt_ent, eb * UFS_BLOCK) ||
	    (e = cow_raw_read(lba, 1, cow_gpt_chk)) || memcmp(cow_gpt_chk, cow_gpt_hdr, UFS_BLOCK)) {
		printf("COW SLOT: %s: VERIFY FAILED (%d)\n", which, e);
		return e ? e : EIO;
	}
	*changed = 1;
	printf("COW SLOT: %s: written and verified\n", which);
	return 0;
}

void cow_slot_mark(void);
void
cow_slot_mark(void)
{
	int mode = 2;	/* CowiOS steel: on unless cowslot=0 */
	PE_parse_boot_argn("cowslot", &mode, sizeof(mode));
	if (mode <= 0 || !su.ready || su.lun != 0) {
		return;
	}
	lck_mtx_lock(&sweet_ufs_lock);
	int changed = 0, e = cow_slot_one(1, mode, "primary", &changed);
	if (!e) {
		uint64_t alt;
		memcpy(&alt, cow_gpt_hdr + 32, 8);     /* AlternateLBA of the (possibly updated) primary */
		if (alt > 1) {
			cow_slot_one(alt, mode, "backup", &changed);
		}
	}
	lck_mtx_unlock(&sweet_ufs_lock);
}
