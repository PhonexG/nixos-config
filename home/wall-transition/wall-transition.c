#define _POSIX_C_SOURCE 200809L

#include <cairo/cairo.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>

#include "wlr-layer-shell-unstable-v1-client-protocol.h"

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static volatile sig_atomic_t g_swap_done = 0;
static volatile sig_atomic_t g_quit = 0;

static void handle_sigusr1(int sig) {
    (void)sig;
    g_swap_done = 1;
}

static void handle_sigterm(int sig) {
    (void)sig;
    g_quit = 1;
}

static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static double clamp01(double v) {
    return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
}

static double ease_out_cubic(double t) {
    t = clamp01(t);
    double f = 1.0 - t;
    return 1.0 - f * f * f;
}

static double ease_in_out_quad(double t) {
    t = clamp01(t);
    return t < 0.5 ? 2.0 * t * t : 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0;
}

/* Deterministic pseudo-random for lightning jags & sparks */
static double hash01(uint32_t x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    x ^= x >> 16;
    return (double)(x & 0x00ffffffu) / (double)0x01000000u;
}

struct shm_buf {
    struct wl_buffer *wl_buf;
    void *data;
    size_t size;
    int width;
    int height;
    int stride;
    bool busy;
};

static void buf_release(void *data, struct wl_buffer *wl_buffer) {
    (void)wl_buffer;
    struct shm_buf *b = data;
    b->busy = false;
}

static const struct wl_buffer_listener buf_listener = {
    .release = buf_release,
};

static int create_shm_file(size_t size) {
    char name[64];
    for (int i = 0; i < 16; i++) {
        snprintf(name, sizeof(name), "/wall-trans-%d-%d", (int)getpid(), i);
        int fd = shm_open(name, O_RDWR | O_CREAT | O_EXCL, 0600);
        if (fd >= 0) {
            shm_unlink(name);
            if (ftruncate(fd, (off_t)size) == 0) {
                return fd;
            }
            close(fd);
            return -1;
        }
    }
    return -1;
}

static bool init_shm_buf(struct wl_shm *shm, struct shm_buf *b, int w, int h) {
    int stride = cairo_format_stride_for_width(CAIRO_FORMAT_ARGB32, w);
    size_t size = (size_t)stride * (size_t)h;
    int fd = create_shm_file(size);
    if (fd < 0) return false;

    void *data = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (data == MAP_FAILED) {
        close(fd);
        return false;
    }

    struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, (int32_t)size);
    b->wl_buf = wl_shm_pool_create_buffer(pool, 0, w, h, stride, WL_SHM_FORMAT_ARGB8888);
    wl_shm_pool_destroy(pool);
    close(fd);

    b->data = data;
    b->size = size;
    b->width = w;
    b->height = h;
    b->stride = stride;
    b->busy = false;
    wl_buffer_add_listener(b->wl_buf, &buf_listener, b);
    return true;
}

static void destroy_shm_buf(struct shm_buf *b) {
    if (b->wl_buf) wl_buffer_destroy(b->wl_buf);
    if (b->data && b->data != MAP_FAILED) munmap(b->data, b->size);
    memset(b, 0, sizeof(*b));
}

struct slash_def {
    double x0, y0, x1, y1; /* normalized 0..1 */
    double start_t;
    double dur;
    double width;
    double r, g, b;
};

struct app_state {
    struct wl_display *display;
    struct wl_registry *registry;
    struct wl_compositor *compositor;
    struct wl_shm *shm;
    struct zwlr_layer_shell_v1 *layer_shell;

    struct wl_surface *surface;
    struct zwlr_layer_surface_v1 *layer_surface;
    struct wl_callback *frame_cb;

    struct shm_buf bufs[2];
    int width;
    int height;
    bool configured;
    bool closed;
    bool ready_signaled;

    const char *ready_file;
    double t0;
    double reveal_t0;
    bool revealing;
    uint32_t seed;
};

static void quad_to(cairo_t *cr, double x0, double y0, double qx, double qy, double x2, double y2) {
    double c1x = x0 + (2.0 / 3.0) * (qx - x0);
    double c1y = y0 + (2.0 / 3.0) * (qy - y0);
    double c2x = x2 + (2.0 / 3.0) * (qx - x2);
    double c2y = y2 + (2.0 / 3.0) * (qy - y2);
    cairo_curve_to(cr, c1x, c1y, c2x, c2y, x2, y2);
}

/* Draw a tapered anime katana slash with bloom glow */
static void draw_slash(cairo_t *cr, double x0, double y0, double x1, double y1,
                       double progress, double fade, double max_w,
                       double glow_r, double glow_g, double glow_b) {
    if (progress <= 0.0 || fade <= 0.005) return;

    double p = ease_out_cubic(progress);
    double cx1 = x0 + (x1 - x0) * p;
    double cy1 = y0 + (y1 - y0) * p;

    double dx = cx1 - x0;
    double dy = cy1 - y0;
    double len = hypot(dx, dy);
    if (len < 2.0) return;

    double nx = -dy / len;
    double ny = dx / len;
    double mx = (x0 + cx1) * 0.5;
    double my = (y0 + cy1) * 0.5;

    /* 3 concentric tapered diamond blades: outer bloom -> mid electric -> white core */
    const double widths[3] = { max_w * 3.2, max_w * 1.45, max_w * 0.45 };
    const double alphas[3] = { 0.22 * fade, 0.55 * fade, 0.98 * fade };

    for (int pass = 0; pass < 3; pass++) {
        double hw = widths[pass] * (0.45 + 0.55 * fade);
        cairo_new_path(cr);
        cairo_move_to(cr, x0, y0);
        quad_to(cr, x0, y0, mx + nx * hw, my + ny * hw, cx1, cy1);
        quad_to(cr, cx1, cy1, mx - nx * hw, my - ny * hw, x0, y0);
        cairo_close_path(cr);

        if (pass == 2) {
            cairo_set_source_rgba(cr, 0.96, 0.98, 1.0, alphas[pass]);
        } else {
            cairo_set_source_rgba(cr, glow_r, glow_g, glow_b, alphas[pass]);
        }
        cairo_fill(cr);
    }
}

/* Draw jagged lightning bolt along a segment */
static void draw_lightning(cairo_t *cr, double x0, double y0, double x1, double y1,
                           double progress, double alpha, double amplitude,
                           uint32_t seed, double r, double g, double b) {
    if (progress <= 0.0 || alpha <= 0.01) return;

    int segs = 18;
    double p = ease_out_cubic(progress);
    double ex = x0 + (x1 - x0) * p;
    double ey = y0 + (y1 - y0) * p;

    double dx = ex - x0;
    double dy = ey - y0;
    double len = hypot(dx, dy);
    if (len < 4.0) return;

    double nx = -dy / len;
    double ny = dx / len;

    double px[20], py[20];
    for (int i = 0; i <= segs; i++) {
        double t = (double)i / (double)segs;
        double env = sin(t * M_PI); /* zero at endpoints */
        double jitter = (hash01(seed + (uint32_t)i * 97u) - 0.5) * 2.0 * amplitude * env;
        px[i] = x0 + dx * t + nx * jitter;
        py[i] = y0 + dy * t + ny * jitter;
    }

    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);

    /* Outer glow */
    cairo_new_path(cr);
    cairo_move_to(cr, px[0], py[0]);
    for (int i = 1; i <= segs; i++) cairo_line_to(cr, px[i], py[i]);
    cairo_set_line_width(cr, 14.0 * alpha + 2.0);
    cairo_set_source_rgba(cr, r, g, b, 0.30 * alpha);
    cairo_stroke(cr);

    /* Mid bolt */
    cairo_new_path(cr);
    cairo_move_to(cr, px[0], py[0]);
    for (int i = 1; i <= segs; i++) cairo_line_to(cr, px[i], py[i]);
    cairo_set_line_width(cr, 5.0 * alpha + 1.0);
    cairo_set_source_rgba(cr, 0.72, 0.90, 1.0, 0.78 * alpha);
    cairo_stroke(cr);

    /* White core */
    cairo_new_path(cr);
    cairo_move_to(cr, px[0], py[0]);
    for (int i = 1; i <= segs; i++) cairo_line_to(cr, px[i], py[i]);
    cairo_set_line_width(cr, 2.0);
    cairo_set_source_rgba(cr, 1.0, 1.0, 1.0, 0.98 * alpha);
    cairo_stroke(cr);

    /* Small branching forks */
    for (int i = 3; i < segs - 2; i += 4) {
        double side = (hash01(seed + (uint32_t)i * 31u) > 0.5) ? 1.0 : -1.0;
        double blen = (35.0 + 65.0 * hash01(seed + (uint32_t)i * 53u)) * p;
        double bx1 = px[i] + (dx / len) * blen * 0.55 + nx * side * blen * 0.75;
        double by1 = py[i] + (dy / len) * blen * 0.55 + ny * side * blen * 0.75;
        double bx2 = bx1 + (dx / len) * blen * 0.45 + nx * side * blen * 0.25;
        double by2 = by1 + (dy / len) * blen * 0.45 + ny * side * blen * 0.25;

        cairo_new_path(cr);
        cairo_move_to(cr, px[i], py[i]);
        cairo_line_to(cr, bx1, by1);
        cairo_line_to(cr, bx2, by2);
        cairo_set_line_width(cr, 2.2);
        cairo_set_source_rgba(cr, r, g, b, 0.65 * alpha);
        cairo_stroke(cr);
    }
}

static void render_frame(struct app_state *st, cairo_t *cr, double elapsed) {
    double W = (double)st->width;
    double H = (double)st->height;

    /* Clear transparent */
    cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.0);
    cairo_paint(cr);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

    /*
     * Timeline:
     *   Phase 1 (0.00 -> 0.22s): Dark dimensional veil rises + 5 rapid slashes + final diagonal lightning cleave.
     *   At 0.22s: 100% opaque cover -> signal SWAP to apply-wallpaper.sh.
     *   Phase 2 (0.22s -> SIGUSR1 or 0.52s max): Hold cleave peak while wallpaper swaps cleanly behind it.
     *   Phase 3 (reveal 0.00 -> 0.34s): Veil splits diagonally apart along the main cleave + lightning/sparks fade!
     */
    const double BUILD_END = 0.33;
    const double MAX_HOLD  = 1.50;
    const double REVEAL_DUR = 0.36;

    if (elapsed >= BUILD_END && !st->ready_signaled) {
        st->ready_signaled = true;
        if (st->ready_file && st->ready_file[0]) {
            int fd = open(st->ready_file, O_WRONLY | O_CREAT | O_TRUNC, 0600);
            if (fd >= 0) {
                (void)write(fd, "1\n", 2);
                close(fd);
            }
        }
    }

    if (!st->revealing && st->ready_signaled) {
        if (g_swap_done || elapsed >= BUILD_END + MAX_HOLD) {
            st->revealing = true;
            st->reveal_t0 = elapsed;
        }
    }

    double rev_t = st->revealing ? clamp01((elapsed - st->reveal_t0) / REVEAL_DUR) : 0.0;
    if (st->revealing && rev_t >= 1.0) {
        g_quit = 1;
        return;
    }

    /* Main diagonal cleave: top-right (1.06, -0.06) -> bottom-left (-0.06, 1.06) */
    double mx0 = W * 1.06, my0 = -H * 0.06;
    double mx1 = -W * 0.06, my1 = H * 1.06;
    double diag = hypot(W, H);
    /* Unit normal perpendicular to main diagonal */
    double ux = -H / diag;
    double uy = -W / diag;

    if (!st->revealing) {
        /* Phase 1 & 2: Veil rises smoothly to 0.992 by 0.32s */
        double veil_a = 0.992 * ease_in_out_quad(elapsed / 0.32);
        cairo_set_source_rgba(cr, 0.045, 0.055, 0.105, veil_a);
        cairo_rectangle(cr, 0, 0, W, H);
        cairo_fill(cr);

        /* 5 cinematic preliminary multi-slashes */
        static const struct slash_def slashes[5] = {
            { 0.05, 0.18, 0.92, 0.34, 0.00, 0.15, 7.5,  0.38, 0.78, 1.00 },
            { 0.96, 0.28, 0.12, 0.72, 0.05, 0.15, 9.0,  0.55, 0.52, 1.00 },
            { 0.18, 0.04, 0.78, 0.96, 0.10, 0.15, 8.0,  0.35, 0.85, 1.00 },
            { 0.88, 0.78, 0.06, 0.48, 0.15, 0.15, 9.5,  0.62, 0.48, 1.00 },
            { 0.25, 0.94, 0.86, 0.08, 0.20, 0.14, 8.5,  0.42, 0.82, 1.00 },
        };

        for (int i = 0; i < 5; i++) {
            double lt = (elapsed - slashes[i].start_t) / slashes[i].dur;
            if (lt > 0.0) {
                double fade = 1.0 - clamp01((elapsed - (slashes[i].start_t + slashes[i].dur)) / 0.28);
                draw_slash(cr,
                           slashes[i].x0 * W, slashes[i].y0 * H,
                           slashes[i].x1 * W, slashes[i].y1 * H,
                           clamp01(lt), fade, slashes[i].width,
                           slashes[i].r, slashes[i].g, slashes[i].b);
            }
        }

        /* Final big diagonal cleave + lightning strike (razor-fast: 0.24s -> 0.315s) */
        double main_p = clamp01((elapsed - 0.24) / 0.075);
        if (main_p > 0.0) {
            uint32_t frame_seed = st->seed + (uint32_t)(elapsed * 36.0) * 131u;
            draw_slash(cr, mx0, my0, mx1, my1, main_p, 1.0, 24.0, 0.42, 0.78, 1.0);
            draw_lightning(cr, mx0, my0, mx1, my1, main_p, 1.0, 28.0, frame_seed, 0.45, 0.80, 1.0);

            /* Brief crisp white-blue flash right at peak (0.28 -> 0.37s) */
            double flash = 1.0 - fabs(elapsed - 0.325) / 0.055;
            if (flash > 0.0) {
                cairo_set_source_rgba(cr, 0.82, 0.92, 1.0, 0.45 * flash);
                cairo_rectangle(cr, 0, 0, W, H);
                cairo_fill(cr);
            }
        }
    } else {
        /* Phase 3: Dimensional cleave opens! Two halves slide apart along normal (ux, uy) */
        double open = ease_out_cubic(rev_t);
        double shift = open * (diag * 0.62);
        double veil_fade = 1.0 - ease_in_out_quad(clamp01((rev_t - 0.35) / 0.65));

        if (veil_fade > 0.01) {
            cairo_set_source_rgba(cr, 0.045, 0.055, 0.105, veil_fade);

            /* Upper-left half */
            cairo_save(cr);
            cairo_translate(cr, ux * shift, uy * shift);
            cairo_new_path(cr);
            cairo_move_to(cr, -W, -H);
            cairo_line_to(cr, mx0, my0);
            cairo_line_to(cr, mx1, my1);
            cairo_line_to(cr, -W, H * 2.0);
            cairo_close_path(cr);
            cairo_fill(cr);
            cairo_restore(cr);

            /* Lower-right half */
            cairo_save(cr);
            cairo_translate(cr, -ux * shift, -uy * shift);
            cairo_new_path(cr);
            cairo_move_to(cr, W * 2.0, -H);
            cairo_line_to(cr, W * 2.0, H * 2.0);
            cairo_line_to(cr, mx1, my1);
            cairo_line_to(cr, mx0, my0);
            cairo_close_path(cr);
            cairo_fill(cr);
            cairo_restore(cr);

            /* Glowing cut edges on both sliding halves */
            double edge_a = (1.0 - open) * 0.95;
            if (edge_a > 0.02) {
                cairo_set_line_width(cr, 5.0 * (1.0 - open * 0.6));
                cairo_set_source_rgba(cr, 0.55, 0.86, 1.0, edge_a);
                cairo_move_to(cr, mx0 + ux * shift, my0 + uy * shift);
                cairo_line_to(cr, mx1 + ux * shift, my1 + uy * shift);
                cairo_stroke(cr);

                cairo_move_to(cr, mx0 - ux * shift, my0 - uy * shift);
                cairo_line_to(cr, mx1 - ux * shift, my1 - uy * shift);
                cairo_stroke(cr);
            }
        }

        /* Fading residual lightning & sparks along the center cleave */
        double bolt_a = 1.0 - ease_out_cubic(clamp01(rev_t / 0.72));
        if (bolt_a > 0.02) {
            uint32_t frame_seed = st->seed + (uint32_t)(elapsed * 30.0) * 193u;
            draw_lightning(cr, mx0, my0, mx1, my1, 1.0, bolt_a, 18.0 * (1.0 + rev_t), frame_seed, 0.45, 0.80, 1.0);
        }

        /* Electric sparks flying outward from the cleave */
        double spark_a = 1.0 - clamp01(rev_t / 0.95);
        if (spark_a > 0.02) {
            for (int i = 0; i < 24; i++) {
                double frac = hash01(st->seed + (uint32_t)i * 71u);
                double sx = mx0 + (mx1 - mx0) * frac;
                double sy = my0 + (my1 - my0) * frac;
                double side = (i % 2 == 0) ? 1.0 : -1.0;
                double spd = 120.0 + 260.0 * hash01(st->seed + (uint32_t)i * 113u);
                double drift = (hash01(st->seed + (uint32_t)i * 151u) - 0.5) * 90.0;
                double px = sx + ux * side * spd * open + (mx1 - mx0) / diag * drift * open;
                double py = sy + uy * side * spd * open + (my1 - my0) / diag * drift * open;
                double rad = (1.8 + 2.8 * hash01(st->seed + (uint32_t)i * 19u)) * spark_a;

                cairo_set_source_rgba(cr, 0.72, 0.92, 1.0, 0.90 * spark_a);
                cairo_arc(cr, px, py, rad, 0, 2.0 * M_PI);
                cairo_fill(cr);
            }
        }
    }
}

static void schedule_frame(struct app_state *st);

static void do_draw(struct app_state *st) {
    if (!st->configured || st->closed || g_quit) return;

    struct shm_buf *b = NULL;
    for (int i = 0; i < 2; i++) {
        if (!st->bufs[i].busy) {
            b = &st->bufs[i];
            break;
        }
    }
    if (!b) return;

    if (!b->wl_buf || b->width != st->width || b->height != st->height) {
        destroy_shm_buf(b);
        if (!init_shm_buf(st->shm, b, st->width, st->height)) {
            g_quit = 1;
            return;
        }
    }

    double elapsed = now_sec() - st->t0;

    cairo_surface_t *cs = cairo_image_surface_create_for_data(
        b->data, CAIRO_FORMAT_ARGB32, b->width, b->height, b->stride);
    cairo_t *cr = cairo_create(cs);

    render_frame(st, cr, elapsed);

    cairo_destroy(cr);
    cairo_surface_destroy(cs);

    if (g_quit) return;

    b->busy = true;
    wl_surface_attach(st->surface, b->wl_buf, 0, 0);
    wl_surface_damage_buffer(st->surface, 0, 0, b->width, b->height);
    schedule_frame(st);
    wl_surface_commit(st->surface);
}

static void frame_done(void *data, struct wl_callback *cb, uint32_t time) {
    (void)time;
    struct app_state *st = data;
    wl_callback_destroy(cb);
    st->frame_cb = NULL;
    do_draw(st);
}

static const struct wl_callback_listener frame_listener = {
    .done = frame_done,
};

static void schedule_frame(struct app_state *st) {
    if (st->frame_cb) wl_callback_destroy(st->frame_cb);
    st->frame_cb = wl_surface_frame(st->surface);
    wl_callback_add_listener(st->frame_cb, &frame_listener, st);
}

static void layer_configure(void *data, struct zwlr_layer_surface_v1 *ls,
                            uint32_t serial, uint32_t w, uint32_t h) {
    struct app_state *st = data;
    zwlr_layer_surface_v1_ack_configure(ls, serial);
    st->width = (int)(w > 0 ? w : 1920);
    st->height = (int)(h > 0 ? h : 1200);
    if (!st->configured) {
        st->configured = true;
        st->t0 = now_sec();
        do_draw(st);
    }
}

static void layer_closed(void *data, struct zwlr_layer_surface_v1 *ls) {
    (void)ls;
    struct app_state *st = data;
    st->closed = true;
    g_quit = 1;
}

static const struct zwlr_layer_surface_v1_listener layer_listener = {
    .configure = layer_configure,
    .closed = layer_closed,
};

static void registry_global(void *data, struct wl_registry *reg,
                            uint32_t name, const char *iface, uint32_t ver) {
    struct app_state *st = data;
    if (strcmp(iface, wl_compositor_interface.name) == 0) {
        st->compositor = wl_registry_bind(reg, name, &wl_compositor_interface, ver < 4 ? ver : 4);
    } else if (strcmp(iface, wl_shm_interface.name) == 0) {
        st->shm = wl_registry_bind(reg, name, &wl_shm_interface, 1);
    } else if (strcmp(iface, zwlr_layer_shell_v1_interface.name) == 0) {
        st->layer_shell = wl_registry_bind(reg, name, &zwlr_layer_shell_v1_interface, 1);
    }
}

static void registry_global_remove(void *data, struct wl_registry *reg, uint32_t name) {
    (void)data; (void)reg; (void)name;
}

static const struct wl_registry_listener reg_listener = {
    .global = registry_global,
    .global_remove = registry_global_remove,
};

int main(int argc, char **argv) {
    struct app_state st;
    memset(&st, 0, sizeof(st));
    st.seed = (uint32_t)time(NULL) ^ (uint32_t)getpid();

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--ready-file") == 0 && i + 1 < argc) {
            st.ready_file = argv[++i];
        }
    }

    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = handle_sigusr1;
    sigaction(SIGUSR1, &sa, NULL);
    sa.sa_handler = handle_sigterm;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    st.display = wl_display_connect(NULL);
    if (!st.display) {
        fprintf(stderr, "wall-transition: cannot connect to Wayland display\n");
        return 1;
    }

    st.registry = wl_display_get_registry(st.display);
    wl_registry_add_listener(st.registry, &reg_listener, &st);
    wl_display_roundtrip(st.display);

    if (!st.compositor || !st.shm || !st.layer_shell) {
        fprintf(stderr, "wall-transition: missing compositor/shm/wlr-layer-shell\n");
        return 1;
    }

    st.surface = wl_compositor_create_surface(st.compositor);

    /* Click-through: empty input region */
    struct wl_region *empty = wl_compositor_create_region(st.compositor);
    wl_surface_set_input_region(st.surface, empty);
    wl_region_destroy(empty);

    /* Render on BOTTOM layer: above background (swww/mpvpaper), below windows & Ironbar */
    st.layer_surface = zwlr_layer_shell_v1_get_layer_surface(
        st.layer_shell, st.surface, NULL,
        ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM, "wall-transition");
    zwlr_layer_surface_v1_set_anchor(st.layer_surface,
        ZWLR_LAYER_SURFACE_V1_ANCHOR_TOP |
        ZWLR_LAYER_SURFACE_V1_ANCHOR_BOTTOM |
        ZWLR_LAYER_SURFACE_V1_ANCHOR_LEFT |
        ZWLR_LAYER_SURFACE_V1_ANCHOR_RIGHT);
    zwlr_layer_surface_v1_set_exclusive_zone(st.layer_surface, -1);
    zwlr_layer_surface_v1_set_keyboard_interactivity(
        st.layer_surface, ZWLR_LAYER_SURFACE_V1_KEYBOARD_INTERACTIVITY_NONE);
    zwlr_layer_surface_v1_add_listener(st.layer_surface, &layer_listener, &st);

    wl_surface_commit(st.surface);

    while (!g_quit && wl_display_dispatch(st.display) != -1) {
        /* frame callbacks drive rendering at monitor refresh rate */
    }

    if (st.frame_cb) wl_callback_destroy(st.frame_cb);
    destroy_shm_buf(&st.bufs[0]);
    destroy_shm_buf(&st.bufs[1]);
    if (st.layer_surface) zwlr_layer_surface_v1_destroy(st.layer_surface);
    if (st.surface) wl_surface_destroy(st.surface);
    if (st.layer_shell) zwlr_layer_shell_v1_destroy(st.layer_shell);
    if (st.shm) wl_shm_destroy(st.shm);
    if (st.compositor) wl_compositor_destroy(st.compositor);
    if (st.registry) wl_registry_destroy(st.registry);
    wl_display_disconnect(st.display);
    return 0;
}
