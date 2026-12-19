/* Initialize CowiOS wall time with a calibration for the read-only RTC. */
#include <errno.h>
#include <inttypes.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>

#define CONFIG "/private/var/db/cowios-clock/offset"
#define MIN_EPOCH INT64_C(1577836800)
#define MAX_EPOCH INT64_C(4102444800)
#define RTC_CLOCK_TOLERANCE 10

static bool
valid_epoch(int64_t value)
{
    return MIN_EPOCH <= value && value < MAX_EPOCH;
}

static bool
parse_seconds(const char *arg, int64_t *result)
{
    char *end;
    errno = 0;
    intmax_t value = strtoimax(arg, &end, 10);
    if (errno != 0 || end == arg || *end != '\0' || value < 0 || value >= MAX_EPOCH) {
        return false;
    }
    *result = value;
    return true;
}

static bool
read_calibration(int64_t *offset, int64_t *sample)
{
    char offset_text[48], sample_text[48], extra;
    FILE *file = fopen(CONFIG, "r");
    if (file == NULL) {
        perror(CONFIG);
        return false;
    }
    bool ok = fscanf(file, "%47s %47s %c", offset_text, sample_text, &extra) == 2 && !ferror(file);
    fclose(file);
    if (!ok || !parse_seconds(offset_text, offset) || !parse_seconds(sample_text, sample) ||
        !valid_epoch(*offset + *sample) || *sample >= MIN_EPOCH) {
        fprintf(stderr, "invalid RTC calibration\n");
        return false;
    }
    return true;
}

static int
set_clock(int64_t epoch, const char *source)
{
    struct timeval value = { .tv_sec = (time_t)epoch, .tv_usec = 0 };
    if (!valid_epoch(epoch)) {
        fprintf(stderr, "invalid UTC epoch\n");
        return 1;
    }
    if (settimeofday(&value, NULL) != 0) {
        perror("settimeofday");
        return 1;
    }
    printf("clock-set %" PRId64 " (%s)\n", epoch, source);
    return 0;
}

int
main(int argc, char **argv)
{
    int64_t now = (int64_t)time(NULL), offset, sample;

    if (argc == 3 && strcmp(argv[1], "--set") == 0) {
        return parse_seconds(argv[2], &now) ? set_clock(now, "computer") : 2;
    }
    if (argc != 1) {
        return 2;
    }
    if (valid_epoch(now)) {
        return 0;
    }
    if (!read_calibration(&offset, &sample)) {
        return 1;
    }
    if (now < 0 || now + RTC_CLOCK_TOLERANCE < sample) {
        fprintf(stderr, "RTC went backwards; calibrate again from the computer\n");
        return 1;
    }
    return set_clock(now + offset, "saved RTC calibration");
}
