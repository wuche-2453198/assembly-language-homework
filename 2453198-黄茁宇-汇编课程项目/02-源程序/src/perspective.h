#pragma once

#include "scanlite/scanlite.h"

#include <array>
#include <cmath>
#include <optional>

namespace scanlite {

// Oriented, packed 8-bit samples. JPEG/PNG are sRGB RGBA on white, PGM is gray.
struct Raster {
    std::size_t width, height, channels;
    std::vector<std::uint8_t> pixels;
    const std::uint8_t* at(std::size_t x, std::size_t y) const {
        return pixels.data() + (y * width + x) * channels;
    }
    void validate() const;
};

struct Point { double x, y; };
using Corners = std::array<Point, 4>; // TL, TR, BR, BL, pixel centers, y increases downward

struct Projection {
    std::size_t width, height;
    // Inverse projective map from the unit square to the source page.
    double a, b, c, d, e, f, g, h;
    Point map(double u, double v) const {
        const double z = std::fma(h, v, std::fma(g, u, 1.0));
        return {(std::fma(a, u, b * v) + c) / z, (std::fma(d, u, e * v) + f) / z};
    }
};

Projection projection(std::size_t width, std::size_t height, const Corners& corners);
GrayImage grayscale(const Raster& source);
enum class Warp { Reference, Accelerated };
GrayImage rectify(const Raster& source, const Corners& corners, Warp warp = Warp::Reference);
#ifdef SCANLITE_NEON
// Packed rows, two outputs per pair. The final odd pixel is handled by C++.
extern "C" void scan_warp_rgba_pairs(const std::uint8_t* source, std::uint8_t* output,
                                     std::size_t width, std::size_t height, std::size_t pairs,
                                     const Projection* transform, double v);
#endif
std::optional<Corners> detect_page(const Raster& source);

}  // namespace scanlite
