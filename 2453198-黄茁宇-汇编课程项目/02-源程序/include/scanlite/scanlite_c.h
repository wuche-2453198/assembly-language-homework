#ifndef SCANLITE_C_H
#define SCANLITE_C_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct scanlite_page scanlite_page;
typedef struct { int background, window; double k; } scanlite_settings;
typedef enum {
    SCAN_INTEGRAL, SCAN_ROLLING, SCAN_COLUMNS, SCAN_PAIRS, SCAN_NEON
} scanlite_variant;
typedef struct {
    double geometry_ms, compensate_ms, binary_ms, total_ms;
    size_t workspace_bytes, gray_diff, enhanced_diff, binary_diff;
} scanlite_stats;

typedef struct { double x, y; } scanlite_point;
typedef struct { scanlite_point tl, tr, br, bl; } scanlite_quad;
typedef struct {
    const uint8_t* pixels;
    size_t width, height, channels; // Packed gray (1) or opaque sRGB RGBA (4).
} scanlite_raster;

typedef struct {
    const uint8_t* pixels;
    size_t width;
    size_t height;
    size_t stride;
} scanlite_view;

// Synchronous. Pass a local file system path. Returns NULL on failure.
// Optional error storage belongs to the caller and includes room for a NUL.
scanlite_page* scanlite_open(const char* path, char* error, size_t capacity);
// Reopen a queued page with its saved crop and filters in one pass.
scanlite_page* scanlite_open_config(const char* path, const scanlite_quad* corners,
                                    scanlite_settings settings, char* error, size_t capacity);

// Pixel centers in the oriented original, (0,0) at the top left.
// Original storage is borrowed until close. Detection returns 0 on failure.
scanlite_raster scanlite_original(const scanlite_page* page);
int scanlite_detect(const scanlite_page* page, scanlite_quad* output);
int scanlite_valid(const scanlite_page* page, scanlite_quad corners);
// New independently owned result, always sampled from the original. NULL corners reset.
scanlite_page* scanlite_correct(const scanlite_page* page, const scanlite_quad* corners);
// Reuse the same aligned input. The new result owns a separate filter output.
scanlite_page* scanlite_adjust(const scanlite_page* page, scanlite_settings settings);
double scanlite_decode_ms(const scanlite_page* page);
// One warm-up, three timed trials. 1 = success, 0 = error, -1 = integral memory limit.
int scanlite_measure(const scanlite_page* page, scanlite_variant variant, scanlite_stats* stats);

// Borrowed 8-bit rows, valid until scanlite_close. A NULL page yields an empty view.
scanlite_view scanlite_aligned(const scanlite_page* page);
scanlite_view scanlite_enhanced(const scanlite_page* page);
scanlite_view scanlite_binary(const scanlite_page* page);
void scanlite_close(scanlite_page* page);

#ifdef __cplusplus
}
#endif

#endif
