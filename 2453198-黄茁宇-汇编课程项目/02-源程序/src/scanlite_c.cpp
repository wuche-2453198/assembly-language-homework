#include "scanlite/scanlite_c.h"
#include "filters.h"
#include "image_io.h"

#include <cstdio>
#include <chrono>
#include <memory>
#include <stdexcept>

struct scanlite_page {
    std::shared_ptr<const scanlite::Raster> source;
    std::shared_ptr<const scanlite::GrayImage> input;
    std::optional<scanlite::Corners> corners;
    scanlite_settings settings{101, 31, 0.2};
    double decode_ms = 0;
    scanlite::GrayImage enhanced{}, binary{};
};

using Clock = std::chrono::steady_clock;
static double elapsed(Clock::time_point a, Clock::time_point b) {
    return std::chrono::duration<double, std::milli>(b-a).count();
}

static scanlite_view view(const scanlite::GrayImage& image) {
    const auto v = image.view();
    return {v.data, v.width, v.height, v.stride};
}

static scanlite::Corners points(scanlite_quad q) {
    return {{{q.tl.x, q.tl.y}, {q.tr.x, q.tr.y}, {q.br.x, q.br.y}, {q.bl.x, q.bl.y}}};
}

static scanlite::GrayImage aligned(const scanlite_page& page, scanlite::Warp warp) {
    return page.corners ? scanlite::rectify(*page.source, *page.corners, warp)
                        : scanlite::grayscale(*page.source);
}

static scanlite_page* process(std::unique_ptr<scanlite_page> page) {
    if (!page->input) {
        page->input = std::make_shared<scanlite::GrayImage>(aligned(*page, scanlite::Warp::Accelerated));
    }
#ifdef SCANLITE_NEON
    scanlite::Filters filters(scanlite::Backend::Neon);
#else
    scanlite::Filters filters(scanlite::Backend::Rolling);
#endif
    filters.compensate(page->input->view(), page->enhanced, page->settings.background);
    filters.sauvola(page->enhanced.view(), page->binary, page->settings.window, page->settings.k);
    return page.release();
}

scanlite_page* scanlite_open(const char* path, char* error, size_t capacity) {
    return scanlite_open_config(path, nullptr, {101, 31, 0.2}, error, capacity);
}

scanlite_page* scanlite_open_config(const char* path, const scanlite_quad* corners,
                                    scanlite_settings settings, char* error, size_t capacity) {
    if (error && capacity) error[0] = '\0';
    try {
        if (!path || !*path) throw std::invalid_argument("missing input path");
        auto page = std::make_unique<scanlite_page>();
        page->settings = settings;
        if (corners) page->corners = points(*corners);
        const auto start = Clock::now();
        page->source = std::make_shared<scanlite::Raster>(scanlite::read_raster(path));
        page->decode_ms = elapsed(start, Clock::now());
        return process(std::move(page));
    } catch (const std::exception& e) {
        if (error && capacity) std::snprintf(error, capacity, "%s", e.what());
    } catch (...) {
        if (error && capacity) std::snprintf(error, capacity, "scan failed");
    }
    return nullptr;
}

scanlite_raster scanlite_original(const scanlite_page* page) {
    if (!page) return {};
    const auto& r = *page->source;
    return {r.pixels.data(), r.width, r.height, r.channels};
}

int scanlite_detect(const scanlite_page* page, scanlite_quad* output) {
    if (!page || !output) return 0;
    try {
        const auto q = scanlite::detect_page(*page->source);
        if (!q) return 0;
        const auto& [a, b, c, d] = *q;
        *output = {{a.x, a.y}, {b.x, b.y}, {c.x, c.y}, {d.x, d.y}};
        return 1;
    } catch (...) { return 0; }
}

int scanlite_valid(const scanlite_page* page, scanlite_quad corners) {
    if (!page) return 0;
    try {
        scanlite::projection(page->source->width, page->source->height, points(corners));
        return 1;
    } catch (...) { return 0; }
}

scanlite_page* scanlite_correct(const scanlite_page* page, const scanlite_quad* corners) {
    if (!page) return nullptr;
    try {
        auto result = std::make_unique<scanlite_page>();
        result->source = page->source;
        result->decode_ms = page->decode_ms;
        result->settings = page->settings;
        if (corners) result->corners = points(*corners);
        return process(std::move(result));
    }
    catch (...) { return nullptr; }
}

scanlite_page* scanlite_adjust(const scanlite_page* page, scanlite_settings settings) {
    if (!page) return nullptr;
    try {
        auto result = std::make_unique<scanlite_page>();
        result->source = page->source;
        result->input = page->input;
        result->corners = page->corners;
        result->settings = settings;
        result->decode_ms = page->decode_ms;
        return process(std::move(result));
    } catch (...) { return nullptr; }
}

double scanlite_decode_ms(const scanlite_page* page) { return page ? page->decode_ms : 0; }

scanlite_view scanlite_aligned(const scanlite_page* page) {
    return page ? view(*page->input) : scanlite_view{};
}

static std::size_t differences(const scanlite::GrayImage& a, const scanlite::GrayImage& b) {
    if (a.width != b.width || a.height != b.height) throw std::runtime_error("size mismatch");
    std::size_t count = 0;
    for (std::size_t i = 0; i < a.pixels.size(); ++i) count += a.pixels[i] != b.pixels[i];
    return count;
}

int scanlite_measure(const scanlite_page* page, scanlite_variant variant, scanlite_stats* stats) {
    if (!page || !stats) return 0;
    try {
        using namespace scanlite;
        auto backend = Backend::Rolling;
        const auto s = page->settings;
        switch (variant) {
            case SCAN_INTEGRAL: {
                // Limit the optional comparison's tables, not the user's scan.
                const auto w = page->input->width, h = page->input->height;
                const auto bytes = [&](int window, int tables) {
                    return 8.0 * tables * (w + window) * (h + window);
                };
                if (std::max(bytes(s.background, 1), bytes(s.window, 2)) > 384 * 1024 * 1024) return -1;
                backend = Backend::Integral;
                break;
            }
            case SCAN_ROLLING: break;
#ifdef SCANLITE_NEON
            case SCAN_COLUMNS: backend = Backend::Columns; break;
            case SCAN_PAIRS:
            case SCAN_NEON: backend = Backend::Neon; break;
#endif
            default: return 0;
        }
        const auto warp = variant == SCAN_NEON ? Warp::Accelerated : Warp::Reference;
        Filters filters(backend);
        GrayImage enhanced{}, binary{};
        scanlite_stats times[3]{};
        for (int i = -1; i < 3; ++i) {
            const auto t0 = Clock::now();
            const auto gray = aligned(*page, warp);
            const auto t1 = Clock::now();
            filters.compensate(gray.view(), enhanced, s.background);
            const auto t2 = Clock::now();
            filters.sauvola(enhanced.view(), binary, s.window, s.k);
            const auto t3 = Clock::now();
            if (i >= 0) times[i] = {elapsed(t0,t1), elapsed(t1,t2), elapsed(t2,t3), elapsed(t0,t3),
                                    filters.bytes(), differences(gray, *page->input),
                                    differences(enhanced, page->enhanced), differences(binary, page->binary)};
        }
        std::sort(times, times + 3, [](const auto& a, const auto& b) { return a.total_ms < b.total_ms; });
        *stats = times[1];
        return 1;
    } catch (...) { return 0; }
}

scanlite_view scanlite_enhanced(const scanlite_page* page) {
    return page ? view(page->enhanced) : scanlite_view{};
}

scanlite_view scanlite_binary(const scanlite_page* page) {
    return page ? view(page->binary) : scanlite_view{};
}

void scanlite_close(scanlite_page* page) {
    delete page;
}
