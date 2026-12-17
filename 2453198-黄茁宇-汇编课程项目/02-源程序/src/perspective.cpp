#include "perspective.h"

#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace scanlite {

void Raster::validate() const {
    if (!width || !height || (channels != 1 && channels != 4) ||
        width > pixels.max_size() / channels / height || pixels.size() != width * height * channels) {
        throw std::invalid_argument("invalid raster");
    }
}

static std::uint8_t gray(int r, int g, int b) {
    return (77 * r + 150 * g + 29 * b + 128) >> 8;
}

GrayImage grayscale(const Raster& source) {
    source.validate();
    if (source.channels == 1) return {source.width, source.height, source.pixels};
    GrayImage result{source.width, source.height, {}};
    result.pixels.resize(source.width * source.height);
    auto* p = source.pixels.data();
    for (auto& pixel : result.pixels) {
        pixel = gray(p[0], p[1], p[2]);
        p += 4;
    }
    return result;
}

Projection projection(std::size_t width, std::size_t height, const Corners& q) {
    const auto invalid = [] { throw std::invalid_argument("invalid page corners: expected TL,TR,BR,BL"); };
    if (width < 2 || height < 2) invalid();
    double length[4];
    for (int i = 0; i < 4; ++i) {
        const auto p = q[i], r = q[(i + 1) % 4], s = q[(i + 2) % 4];
        if (!(p.x >= 0 && p.x <= width - 1 && p.y >= 0 && p.y <= height - 1)) invalid();
        length[i] = std::hypot(r.x - p.x, r.y - p.y);
        const auto cross = (r.x - p.x) * (s.y - r.y) - (r.y - p.y) * (s.x - r.x);
        if (length[i] < 1 || cross < 0.01 * length[i] * std::hypot(s.x - r.x, s.y - r.y)) invalid();
    }
    const auto& [tl, tr, br, bl] = q;
    if (tl.x + bl.x >= tr.x + br.x || tl.y + tr.y >= bl.y + br.y) invalid();

    // Solve the two projective coefficients using the fourth corner constraint.
    const double dx1 = tr.x - br.x, dx2 = bl.x - br.x, dx3 = tl.x - tr.x + br.x - bl.x;
    const double dy1 = tr.y - br.y, dy2 = bl.y - br.y, dy3 = tl.y - tr.y + br.y - bl.y;
    const double det = dx1 * dy2 - dx2 * dy1;
    const double g = (dx3 * dy2 - dx2 * dy3) / det;
    const double h = (dx1 * dy3 - dx3 * dy1) / det;
    // The denominator is affine. Its minimum over the square is at a corner.
    if (!(1 + g > 1e-6 && 1 + h > 1e-6 && 1 + g + h > 1e-6)) invalid();
    auto w = std::size_t(std::round(std::max(length[0], length[2]))) + 1;
    auto rows = std::size_t(std::round(std::max(length[1], length[3]))) + 1;
    // Prevent a thin, diagonal quadrilateral from allocating a huge square.
    if (double(w) * rows > 2.0 * width * height) invalid();
    return {w, rows, tr.x * (1 + g) - tl.x, bl.x * (1 + h) - tl.x, tl.x,
                     tr.y * (1 + g) - tl.y, bl.y * (1 + h) - tl.y, tl.y, g, h};
}

GrayImage rectify(const Raster& source, const Corners& corners, Warp warp) {
    source.validate();
    const auto transform = projection(source.width, source.height, corners);
    GrayImage result{transform.width, transform.height, {}};
    result.pixels.resize(result.width * result.height);
    for (std::size_t y = 0; y < result.height; ++y) {
        const double v = double(y) / (result.height - 1);
        std::size_t x = 0;
#ifdef SCANLITE_NEON
        static_assert(sizeof(Projection) == 80 && offsetof(Projection, a) == 16 &&
                      offsetof(Projection, h) == 72);
        if (warp == Warp::Accelerated && source.channels == 4) {
            scan_warp_rgba_pairs(source.pixels.data(), result.pixels.data() + y * result.width,
                                 source.width, source.height, result.width / 2, &transform, v);
            x = result.width / 2 * 2;
        }
#else
        (void)warp;
#endif
        for (; x < result.width; ++x) {
            const auto p = transform.map(double(x) / (result.width - 1), v);
            const auto sx = std::clamp(p.x, 0.0, double(source.width - 1));
            const auto sy = std::clamp(p.y, 0.0, double(source.height - 1));
            const auto x0 = std::size_t(sx), y0 = std::size_t(sy);
            const auto x1 = std::min(x0 + 1, source.width - 1);
            const auto y1 = std::min(y0 + 1, source.height - 1);
            const double fx = sx - x0, fy = sy - y0;
            const auto* a = source.at(x0, y0);
            const auto* b = source.at(x1, y0);
            const auto* c = source.at(x0, y1);
            const auto* d = source.at(x1, y1);
            auto sample = [&](int channel) {
                const double top = std::fma(fx, b[channel] - a[channel], a[channel]);
                const double bottom = std::fma(fx, d[channel] - c[channel], c[channel]);
                return int(std::fma(fy, bottom - top, top) + 0.5);
            };
            // Resample RGB before converting to gray. No intermediate RGBA page.
            result.pixels[y * result.width + x] = source.channels == 1 ? sample(0) :
                gray(sample(0), sample(1), sample(2));
        }
    }
    return result;
}

}  // namespace scanlite
