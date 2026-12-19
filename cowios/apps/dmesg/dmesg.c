/* dmesg (CowiOS): print the kernel message buffer (root). */
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <stdint.h>
int proc_kmsgbuf(void *buffer, uint32_t buffersize);
int main(void)
{
	uint32_t n = 1 << 20;
	char *b = malloc(n);
	int r = proc_kmsgbuf(b, n);
	if (r <= 0) { perror("proc_kmsgbuf"); return 1; }
	fwrite(b, 1, r, stdout);
	return 0;
}
