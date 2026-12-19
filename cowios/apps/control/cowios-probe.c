/* CowiOS on redfin: capture the active linear display plane and expose bounded diagnostics. */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

enum { W = 360, H = 780 };
#define VIG0_PA UINT64_C(0x0ae05000)

static int
screen(void)
{
    uint32_t reg[16];
    int fd = open("/dev/pmem", O_RDONLY);
    if (fd < 0) {
        perror("open display");
        return 1;
    }
    if (pread(fd, reg, sizeof(reg), VIG0_PA) != sizeof(reg)) {
        fprintf(stderr, "cannot read display registers\n");
        close(fd);
        return 1;
    }
    uint32_t width = reg[1] & 0xffff, height = reg[1] >> 16;
    uint32_t pa = reg[5], stride = reg[9] & 0xffff, format = reg[12];
    size_t bytes = (size_t)stride * height;
    if (!((width == 1125 && height == 2436) ||
          ((width == 1080 || width == 1088) && height == 2340)) ||
        stride < width * 4 || stride > 8192 || pa < 0x80000000 ||
        (uint64_t)pa + bytes > (UINT64_C(1) << 32) || (format & ~(1u << 8)) != 0x236ff) {
        fprintf(stderr, "unsupported display surface (%ux%u, stride %u, format %#x)\n", width, height, stride, format);
        close(fd);
        return 1;
    }
    uint8_t *pixels = malloc(bytes);
    if (!pixels || pread(fd, pixels, bytes, (off_t)pa) != (ssize_t)bytes) {
        fprintf(stderr, "could not read active display surface\n");
        free(pixels);
        close(fd);
        return 1;
    }
    close(fd);
    printf("P6\n%d %d\n255\n", W, H);
    uint8_t row[W * 3];
    for (unsigned y = 0; y < H; y++) {
        for (unsigned x = 0; x < W; x++) {
            const uint8_t *px = pixels + (y * height / H) * stride + (x * width / W) * 4;
            row[3 * x] = px[2];
            row[3 * x + 1] = px[1];
            row[3 * x + 2] = px[0];
        }
        if (fwrite(row, 1, sizeof(row), stdout) != sizeof(row)) {
            free(pixels);
            return 1;
        }
    }
    free(pixels);
    return fflush(stdout) != 0;
}

struct metric { const char *label, *key; int max; };
static const struct metric metrics[] = {
    {"panel_hz", "kern.sweet_fb_hz", -1},
    {"gpu_mhz", "kern.sweet_gpu_mhz", -1},
    {"gpu_governor", "kern.sweet_gpu_dcvs", -1},
    {"scanout_queue", "kern.sweet_scangate_queue", -1},
    {"framehold", "kern.sweet_gov_framehold", 80},
    {"surface_mode", "kern.sweet_surf_inuse", -1},
    {"torch", "kern.sweet_torch", 1000},
};

static void
read_metrics(void)
{
    for (size_t i = 0; i < sizeof(metrics) / sizeof(*metrics); i++) {
        int value;
        size_t len = sizeof(value);
        if (sysctlbyname(metrics[i].key, &value, &len, NULL, 0) == 0 && len == sizeof(value)) {
            printf("%s %d\n", metrics[i].label, value);
        }
    }
}

static int
set_metric(const char *label, const char *requested)
{
    char *end;
    errno = 0;
    long num = strtol(requested, &end, 10);
    if (errno || end == requested || *end || num < 0) {
        return 2;
    }
    for (size_t i = 0; i < sizeof(metrics) / sizeof(*metrics); i++) {
        if (strcmp(label, metrics[i].label) != 0 || num > metrics[i].max) {
            continue;
        }
        int value = (int)num;
        if (sysctlbyname(metrics[i].key, NULL, NULL, &value, sizeof(value)) != 0) {
            perror(metrics[i].label);
            return 1;
        }
        read_metrics();
        return 0;
    }
    fprintf(stderr, "unsupported setting or value\n");
    return 2;
}

int
main(int argc, char **argv)
{
    if (argc == 2 && strcmp(argv[1], "screen") == 0) {
        return screen();
    }
    if (argc == 2 && strcmp(argv[1], "metrics") == 0) {
        read_metrics();
        return 0;
    }
    if (argc == 4 && strcmp(argv[1], "set") == 0) {
        return set_metric(argv[2], argv[3]);
    }
    return 2;
}
