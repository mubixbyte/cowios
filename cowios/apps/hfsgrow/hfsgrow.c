/* hfsgrow: grow the mounted HFS+ root volume in place (HFSIOC_RESIZE_VOLUME, journaled hfs_extendfs).
 * usage: hfsgrow             -> print current size
 *        hfsgrow BYTES       -> resize "/" to BYTES (must be larger, multiple of the block size) */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <errno.h>
#include <sys/mount.h>
#include <sys/ioctl.h>
int fsctl(const char *, unsigned long, void *, unsigned int);

#define HFSIOC_RESIZE_VOLUME _IOW('h', 2, uint64_t)

int main(int argc, char **argv)
{
	struct statfs s;
	if (statfs("/", &s) != 0) { perror("statfs"); return 1; }
	uint64_t cur = (uint64_t)s.f_blocks * s.f_bsize;
	printf("now: %llu bytes (%llu blocks of %u), free %llu, fs %s\n",
	    (unsigned long long)cur, (unsigned long long)s.f_blocks, s.f_bsize,
	    (unsigned long long)s.f_bavail * s.f_bsize, s.f_fstypename);
	if (argc < 2) return 0;
	uint64_t want = strtoull(argv[1], NULL, 0);
	if (want <= cur || want % s.f_bsize) { fprintf(stderr, "refusing: %llu (must be > now and a multiple of %u)\n", (unsigned long long)want, s.f_bsize); return 2; }
	if (fsctl("/", HFSIOC_RESIZE_VOLUME, &want, 0) != 0) { fprintf(stderr, "fsctl: %s\n", strerror(errno)); return 3; }
	if (statfs("/", &s) != 0) { perror("statfs"); return 1; }
	printf("after: %llu bytes, free %llu\n", (unsigned long long)s.f_blocks * s.f_bsize, (unsigned long long)s.f_bavail * s.f_bsize);
	return 0;
}
