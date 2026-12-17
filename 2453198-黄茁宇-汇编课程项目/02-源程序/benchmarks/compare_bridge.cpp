#include "filters.h"

// Single-threaded benchmark only. Both input and output are contiguous;
// the returned storage belongs to the module until the next call.
extern "C" const std::uint8_t* scan_bench_sauvola(const std::uint8_t* pixels,
                                                   std::size_t width, std::size_t height) noexcept {
    try {
        static scanlite::Filters filters(scanlite::Backend::Neon);
        static scanlite::GrayImage binary{};
        filters.sauvola({pixels, width, height, width}, binary, 31);
        return binary.pixels.data();
    } catch (...) {
        return nullptr;
    }
}
