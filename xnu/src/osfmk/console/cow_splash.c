/*
 * CowiOS boot splash (local patch 1999, boot-arg cowsplash=1).
 *
 * The shim leaves the CowiOS picture on the ABL splash framebuffer. With cowsplash=1 the
 * video console draws no boot text (a panic still does), and a kernel thread keeps the
 * picture there and turns an Android-style circular progress indicator under it until
 * the GUI presents its first frame (sweet_console_muted, set by AppleCLCD with
 * sweetfb_noconsole=1), a panic, or 4 minutes.
 */
#include <kern/startup.h>
#include <kern/thread.h>
#include <kern/sched_prim.h>
#include <kern/sched.h>
#include <kern/debug.h>
#include <kern/clock.h>
#include <mach/vm_param.h>
#include <pexpert/pexpert.h>

extern vm_offset_t ml_io_map(vm_offset_t phys_addr, vm_size_t size);
extern int sweet_console_muted;         /* osfmk/console/serial_console.c */

#include "cow_icon.h"
#include "cow_spin.h"

/* COW_ICON_CY / COW_SPIN_CY (centres, panel rows) and the spinner colour come from cow_icon.h */
#define COW_R           COW_SPIN_R
#define COW_G           COW_SPIN_G
#define COW_B           COW_SPIN_B

static volatile uint32_t *cow_fb;
static uint32_t cow_stride, cow_w, cow_h;
static int cow_on = -1;
static int cow_wait_event;

int cow_splash_hold(void);

int
cow_splash_hold(void)
{
	if (cow_on < 0) {
		if (!PE_state.initialized) {
			return 1;	/* boot-args not readable yet (very early console): keep quiet, decide later */
		}
		int v = 0;
		v = 1;	/* CowiOS steel: on unless cowsplash=0 */
		PE_parse_boot_argn("cowsplash", &v, sizeof(v));
		cow_on = v != 0;
	}
	return cow_on;
}

static uint32_t
cow_isqrt(uint32_t v)
{
	uint32_t r = 0, b = 1u << 30;
	while (b > v) {
		b >>= 2;
	}
	while (b) {
		if (v >= r + b) {
			v -= r + b;
			r = (r >> 1) + b;
		} else {
			r >>= 1;
		}
		b >>= 2;
	}
	return r;
}

/* iOS-style rounded corners, applied when drawing: the picture over black, mask = coverage */
static inline uint32_t
cow_round(uint32_t p, uint32_t m)
{
	if (m == 255) {
		return p;
	}
	uint32_t r = ((p >> 16) & 0xff) * m / 255, g = ((p >> 8) & 0xff) * m / 255, b = (p & 0xff) * m / 255;
	return 0xff000000u | (r << 16) | (g << 8) | b;
}

static void
cow_draw_icon(void)
{
	uint32_t x0 = (cow_w - COW_ICON_SIZE) / 2, y0 = COW_ICON_CY - COW_ICON_SIZE / 2;
	for (uint32_t y = 0; y < COW_ICON_SIZE; y++) {
		volatile uint32_t *row = cow_fb + (y0 + y) * cow_stride + x0;
		const uint32_t *src = cow_icon + y * COW_ICON_SIZE;
		const uint8_t *msk = cow_mask + y * COW_ICON_SIZE;
		for (uint32_t x = 0; x < COW_ICON_SIZE; x++) {
			row[x] = cow_round(src[x], msk[x]);
		}
	}
}

/* smoothstep on 0..1024 */
static uint32_t
cow_ease(uint32_t x)
{
	if (x >= 1024) {
		return 1024;
	}
	return (uint32_t)(((uint64_t)x * x * (3 * 1024 - 2 * x)) >> 20);
}

static void
cow_draw_spinner(uint64_t ms)
{
	const uint32_t C = 1333, SPAN = 2844;  /* cycle ms; 250 degrees of 4096 */
	uint32_t k = (uint32_t)(ms / C), p = (uint32_t)(ms % C), half = C / 2;
	uint32_t head = p < half ? cow_ease(p * 1024 / half) : 1024;
	uint32_t tail = p < half ? 0 : cow_ease((p - half) * 1024 / half);
	uint32_t headA = head * SPAN / 1024, tailA = tail * SPAN / 1024;
	uint32_t rot = (uint32_t)((ms * 4096 / 1568) & 4095);
	uint32_t start = (rot + k * SPAN + tailA + 3072) & 4095;
	uint32_t sweep = headA - tailA;
	if (sweep < 137) {
		sweep = 137;
	}
	int32_t ex[2], ey[2];
	uint32_t e[2] = { start, (start + sweep) & 4095 };
	for (int i = 0; i < 2; i++) {
		ex[i] = COW_SR * 16 * cow_cos[e[i]] / 16384;
		ey[i] = COW_SR * 16 * cow_sin[e[i]] / 16384;
	}
	const int32_t capr = COW_SW * 8;        /* cap radius, 1/16 px */
	int32_t fade = ms >= 250 ? 255 : (int32_t)(ms * 255 / 250);   /* fades in already turning */
	uint32_t bx = cow_w / 2 - COW_BOX / 2, by = COW_SPIN_CY - COW_BOX / 2;
	for (int y = 0; y < COW_BOX; y++) {
		volatile uint32_t *row = cow_fb + (by + (uint32_t)y) * cow_stride + bx;
		int32_t py = y * 16 + 8 - COW_BOX * 8;
		for (int x = 0; x < COW_BOX; x++) {
			int i = y * COW_BOX + x;
			int32_t a = 0;
			if (cow_rad[i] && ((uint32_t)(cow_ang[i] - start) & 4095) < sweep) {
				a = cow_rad[i];
			}
			int32_t px = x * 16 + 8 - COW_BOX * 8;
			for (int j = 0; j < 2; j++) {
				int32_t dx = px - ex[j], dy = py - ey[j];
				if (dx > -(capr + 16) && dx < capr + 16 && dy > -(capr + 16) && dy < capr + 16) {
					int32_t c = (capr + 8 - (int32_t)cow_isqrt((uint32_t)(dx * dx + dy * dy))) * 16;
					if (c > 255) {
						c = 255;
					}
					if (c > a) {
						a = c;
					}
				}
			}
			a = a * fade / 255;
			row[x] = 0xff000000u | ((uint32_t)(a * COW_R / 255) << 16) |
			    ((uint32_t)(a * COW_G / 255) << 8) | (uint32_t)(a * COW_B / 255);
		}
	}
}

static void
cow_splash_thread(__unused void *arg, __unused wait_result_t wr)
{
	uint64_t t0 = mach_absolute_time();
	for (uint32_t n = 0;; n++) {
		if (sweet_console_muted || panic_active()) {
			break;
		}
		uint64_t ns;
		absolutetime_to_nanoseconds(mach_absolute_time() - t0, &ns);
		uint64_t ms = ns / 1000000;
		if (ms > 240000) {
			break;
		}
		if (n == 0) {
			uint64_t up;
			absolutetime_to_nanoseconds(mach_absolute_time(), &up);
			printf("COW SPLASH: first frame at %llu ms uptime\n", up / 1000000);
		}
		if (n % 30 == 0) {
			cow_draw_icon();        /* the console may have cleared the screen */
		}
		cow_draw_spinner(ms);
		assert_wait_timeout((event_t)&cow_wait_event, THREAD_UNINT, 33, 1000 * NSEC_PER_USEC);
		thread_block(THREAD_CONTINUE_NULL);
	}
	printf("COW SPLASH: done (gui %d)\n", sweet_console_muted);
	if (sweet_console_muted && !panic_active()) {
		/*
		 * cowpower (CowiOS power profile, needs flamecpufreq=2): 1 = GPU DCVS (kern.sweet_gpu_dcvs 1: the GPU clock
		 * follows the load, floor when idle), 2 = CPU frame hold (kern.sweet_gov_framehold 60: while frames flow every
		 * domain stays >= 60 % of its top, so the governor saves power without making animations stutter).
		 */
		int pw = 0;
		PE_parse_boot_argn("cowpower", &pw, sizeof(pw));
		if (pw & 1) {
			int v = 1;
			extern int cow_set_gpu_dcvs(int);
			printf("COW POWER: gpu dcvs -> %d\n", cow_set_gpu_dcvs(v));
		}
		if (pw & 2) {
			int v = 60;
			extern int cow_set_framehold(int);
			printf("COW POWER: frame hold 60 -> %d\n", cow_set_framehold(v));
		}
		/* iOS is up: after 30 s more, tell the bootloader this slot boots (cowslot, bsd/dev/cow_slot.inc) */
		extern void cow_slot_mark(void);
		assert_wait_timeout((event_t)&cow_wait_event, THREAD_UNINT, 30, NSEC_PER_SEC);
		thread_block(THREAD_CONTINUE_NULL);
		cow_slot_mark();
	}
}

static void
cow_splash_init(void)
{
	if (!cow_splash_hold()) {
		return;
	}
	PE_Video v;
	PE_current_console(&v);
	if (v.v_baseAddr == 0 || v.v_width < COW_ICON_SIZE || v.v_height < COW_SPIN_CY + COW_BOX ||
	    (v.v_rowBytes & 3) || v.v_rowBytes < v.v_width * 4) {
		printf("COW SPLASH: no usable framebuffer\n");
		return;
	}
	cow_w = (uint32_t)v.v_width;
	cow_h = (uint32_t)v.v_height;
	cow_stride = (uint32_t)v.v_rowBytes / 4;
	cow_fb = (volatile uint32_t *)ml_io_map((vm_offset_t)v.v_baseAddr,
	    round_page((vm_size_t)v.v_rowBytes * v.v_height));
	thread_t th;
	/* top kernel priority: the bootstrap thread must not hold the animation back */
	if (kernel_thread_start_priority(cow_splash_thread, NULL, MAXPRI_KERNEL, &th) == KERN_SUCCESS) {
		thread_deallocate(th);
		printf("COW SPLASH: on, fb %llx %ux%u stride %u\n", (unsigned long long)v.v_baseAddr, cow_w, cow_h, cow_stride);
	}
}
STARTUP(EARLY_BOOT, STARTUP_RANK_LAST, cow_splash_init);
