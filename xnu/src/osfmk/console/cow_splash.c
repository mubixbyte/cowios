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


static void
cow_blit(const uint32_t *src, uint32_t w, uint32_t h, uint32_t x0, uint32_t y0)
{
	for (uint32_t y = 0; y < h; y++) {
		volatile uint32_t *row = cow_fb + (y0 + y) * cow_stride + x0;
		for (uint32_t x = 0; x < w; x++) {
			row[x] = src[y * w + x];
		}
	}
}

/* the user's boot screen: logo in the middle, POWERED BY VUNTRAQ at the bottom (cow_icon.h) */
static void
cow_draw_icon(void)
{
	cow_blit(cow_logo, COW_LOGO_W, COW_LOGO_H, COW_LOGO_X, COW_LOGO_Y);
	cow_blit(cow_pb, COW_PB_W, COW_PB_H, COW_PB_X, COW_PB_Y);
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


/*
 * CowiOS boot animation (runs in this thread, in parallel with the boot: nothing waits for it).
 * A: ABL's Google screen (left in the framebuffer by the shim) goes under frosted glass (blur) and fades out.
 * B: our screen unfolds from a vertical seam in the middle and comes from blurred to sharp while it brightens.
 * Integer maths only; the blurred copies are made once; frames touch only the logo boxes.
 */
#include <kern/kalloc.h>
#define COW_A_END       380
#define COW_B_BEGIN     240
#define COW_B_END       1060
#define COW_DS          4

static uint32_t *cow_snap, cow_sw, cow_sh, cow_sx0, cow_sy0, cow_sx1, cow_sy1;
static uint32_t *cow_logo_blur, *cow_pb_blur;
static int cow_a_cleared;

static inline uint32_t
cow_mix(uint32_t a, uint32_t b, uint32_t f)     /* a*(256-f) + b*f */
{
	uint32_t g = 256 - f;
	return 0xff000000u | (((((a >> 16) & 0xff) * g + ((b >> 16) & 0xff) * f) >> 8) << 16) |
	       (((((a >> 8) & 0xff) * g + ((b >> 8) & 0xff) * f) >> 8) << 8) | (((a & 0xff) * g + (b & 0xff) * f) >> 8);
}

static uint32_t *
cow_box_blur(const uint32_t *src, uint32_t w, uint32_t h, int r)
{
	vm_size_t sz = (vm_size_t)w * h * 4;
	uint32_t *tmp = kalloc_data(sz, Z_WAITOK), *dst = kalloc_data(sz, Z_WAITOK);
	if (tmp == NULL || dst == NULL) {
		if (tmp) kfree_data(tmp, sz);
		if (dst) kfree_data(dst, sz);
		return NULL;
	}
	for (int pass = 0; pass < 2; pass++) {
		const uint32_t *in = pass ? tmp : src;
		uint32_t *out = pass ? dst : tmp;
		for (uint32_t y = 0; y < h; y++) {
			for (uint32_t x = 0; x < w; x++) {
				uint32_t sr = 0, sg = 0, sb = 0, n = 0;
				for (int k = -r; k <= r; k++) {
					int xx = pass ? (int)x : (int)x + k, yy = pass ? (int)y + k : (int)y;
					if (xx < 0 || yy < 0 || xx >= (int)w || yy >= (int)h) {
						continue;
					}
					uint32_t p = in[yy * w + xx];
					sr += (p >> 16) & 0xff; sg += (p >> 8) & 0xff; sb += p & 0xff; n++;
				}
				out[y * w + x] = 0xff000000u | ((sr / n) << 16) | ((sg / n) << 8) | (sb / n);
			}
		}
	}
	kfree_data(tmp, sz);
	return dst;
}

static void
cow_anim_prepare(void)
{
	cow_sw = cow_w / COW_DS; cow_sh = cow_h / COW_DS;
	cow_snap = kalloc_data((vm_size_t)cow_sw * cow_sh * 4, Z_WAITOK);
	cow_sx0 = cow_sw; cow_sy0 = cow_sh; cow_sx1 = 0; cow_sy1 = 0;
	if (cow_snap != NULL) {
		for (uint32_t y = 0; y < cow_sh; y++) {
			for (uint32_t x = 0; x < cow_sw; x++) {
				uint32_t p = cow_fb[(y * COW_DS + COW_DS / 2) * cow_stride + x * COW_DS + COW_DS / 2] | 0xff000000u;
				cow_snap[y * cow_sw + x] = p;
				if (((p >> 16) & 0xff) + ((p >> 8) & 0xff) + (p & 0xff) > 60) {
					if (x < cow_sx0) cow_sx0 = x;
					if (y < cow_sy0) cow_sy0 = y;
					if (x > cow_sx1) cow_sx1 = x;
					if (y > cow_sy1) cow_sy1 = y;
				}
			}
		}
	}
	cow_logo_blur = cow_box_blur(cow_logo, COW_LOGO_W, COW_LOGO_H, 9);
	cow_pb_blur = cow_box_blur(cow_pb, COW_PB_W, COW_PB_H, 5);
	printf("COW SPLASH: animation ready (ABL picture box %u,%u-%u,%u at 1/%u)\n", cow_sx0, cow_sy0, cow_sx1, cow_sy1, COW_DS);
}

/* A: frosted fade-out of ABL's picture */
static void
cow_anim_a(uint32_t t)
{
	if (cow_snap == NULL || cow_sx1 < cow_sx0) {
		return;
	}
	uint32_t x0 = cow_sx0 > 2 ? cow_sx0 - 2 : 0, y0 = cow_sy0 > 2 ? cow_sy0 - 2 : 0;
	uint32_t x1 = cow_sx1 + 2 < cow_sw ? cow_sx1 + 2 : cow_sw - 1, y1 = cow_sy1 + 2 < cow_sh ? cow_sy1 + 2 : cow_sh - 1;
	if (t >= COW_A_END) {
		if (!cow_a_cleared) {
			for (uint32_t y = y0 * COW_DS; y < (y1 + 1) * COW_DS; y++) {
				for (uint32_t x = x0 * COW_DS; x < (x1 + 1) * COW_DS; x++) {
					cow_fb[y * cow_stride + x] = 0xff000000u;
				}
			}
			cow_a_cleared = 1;
		}
		return;
	}
	uint32_t fade = 256 - t * 256 / COW_A_END;               /* brightness */
	uint32_t frost = t >= 150 ? 256 : t * 256 / 150;          /* sharp -> blurred */
	for (uint32_t y = y0; y <= y1; y++) {
		for (uint32_t x = x0; x <= x1; x++) {
			uint32_t sr = 0, sg = 0, sb = 0, n = 0;
			for (int dy = -1; dy <= 1; dy++) {
				for (int dx = -1; dx <= 1; dx++) {
					int xx = (int)x + dx, yy = (int)y + dy;
					if (xx < 0 || yy < 0 || xx >= (int)cow_sw || yy >= (int)cow_sh) continue;
					uint32_t p = cow_snap[yy * cow_sw + xx];
					sr += (p >> 16) & 0xff; sg += (p >> 8) & 0xff; sb += p & 0xff; n++;
				}
			}
			uint32_t blur = 0xff000000u | ((sr / n) << 16) | ((sg / n) << 8) | (sb / n);
			uint32_t px = cow_mix(cow_mix(cow_snap[y * cow_sw + x], blur, frost), 0xff000000u, 256 - fade);
			for (uint32_t yy = 0; yy < COW_DS; yy++) {
				volatile uint32_t *row = cow_fb + (y * COW_DS + yy) * cow_stride + x * COW_DS;
				for (uint32_t xx = 0; xx < COW_DS; xx++) {
					row[xx] = px;
				}
			}
		}
	}
}

/* B: one element unfolds from its vertical middle, blurred -> sharp, dark -> bright; u 0..1024 */
static void
cow_anim_elem(const uint32_t *sharp, const uint32_t *blur, uint32_t w, uint32_t h, uint32_t x0, uint32_t y0, uint32_t u)
{
	uint32_t e = 1024 - (1024 - u) * (1024 - u) / 1024;      /* ease-out */
	int32_t hw = (int32_t)(e * (w / 2 + 24) / 1024);
	uint32_t bright = e * 256 / 1024;
	uint32_t sharpen = u <= 300 ? 0 : (u - 300) * 256 / 724;
	for (uint32_t y = 0; y < h; y++) {
		volatile uint32_t *row = cow_fb + (y0 + y) * cow_stride + x0;
		for (uint32_t x = 0; x < w; x++) {
			int32_t dx = (int32_t)x - (int32_t)(w / 2);
			int32_t edge = hw - (dx < 0 ? -dx : dx);
			if (edge <= 0) {
				row[x] = 0xff000000u;
				continue;
			}
			uint32_t m = edge >= 24 ? 256 : (uint32_t)edge * 256 / 24;
			uint32_t p = blur ? cow_mix(blur[y * w + x], sharp[y * w + x], sharpen) : sharp[y * w + x];
			row[x] = cow_mix(0xff000000u, p, bright * m / 256);
		}
	}
}

static void
cow_anim_frame(uint64_t ms)
{
	cow_anim_a((uint32_t)ms);
	if (ms >= COW_B_BEGIN) {
		uint32_t u = (uint32_t)((ms - COW_B_BEGIN) * 1024 / (COW_B_END - COW_B_BEGIN));
		cow_anim_elem(cow_logo, cow_logo_blur, COW_LOGO_W, COW_LOGO_H, COW_LOGO_X, COW_LOGO_Y, u > 1024 ? 1024 : u);
		uint32_t up = u > 160 ? (u - 160) * 1024 / 864 : 0;    /* the signature follows a little later */
		cow_anim_elem(cow_pb, cow_pb_blur, COW_PB_W, COW_PB_H, COW_PB_X, COW_PB_Y, up > 1024 ? 1024 : up);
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
		if (n == 0) {
			cow_anim_prepare();
		}
		if (ms < COW_B_END) {
			cow_anim_frame(ms);
		} else {
			if (n % 30 == 0 || !cow_a_cleared) {
				cow_anim_a(COW_A_END);  /* make sure ABL's picture is gone */
				cow_draw_icon();        /* the console may have cleared the screen */
			}
			cow_draw_spinner(ms - COW_B_END);
		}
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
	if (v.v_baseAddr == 0 || v.v_width < COW_PB_X + COW_PB_W || v.v_height < COW_SPIN_CY + COW_BOX ||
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
