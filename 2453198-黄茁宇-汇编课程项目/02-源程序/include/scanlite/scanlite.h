#pragma once

#include <cstddef>
#include <cstdint>
#include <iosfwd>
#include <vector>

namespace scanlite {

// The caller owns height rows of width readable pixels, separated by stride bytes.
struct GrayView {
    const std::uint8_t* data;
    std::size_t width;
    std::size_t height;
    std::size_t stride;

    const std::uint8_t* row(std::size_t y) const { return data + y * stride; }
    void validate() const;
};

struct GrayImage {
    std::size_t width;
    std::size_t height;
    std::vector<std::uint8_t> pixels;

    GrayView view() const { return {pixels.data(), width, height, width}; }
};

GrayImage read_pgm(std::istream& input);
void write_pgm(std::ostream& output, GrayView image);

// Odd window sizes from 3 to 255. Neighborhoods replicate edge pixels.
GrayImage compensate(GrayView source, int window = 101);
GrayImage sauvola(GrayView source, int window = 31);
GrayImage otsu(GrayView source);

}  // namespace scanlite
