#pragma once

#include "integral.h"

#include <algorithm>

namespace scanlite {

enum class Backend {
    Integral, Rolling,
#ifdef SCANLITE_NEON
    Columns, Neon,
#endif
};

using ColumnUpdate = void(const std::uint8_t*, const std::uint8_t*, std::uint32_t*,
                          std::uint32_t*, std::size_t);
ColumnUpdate update_columns_cpp;
#ifdef SCANLITE_NEON
extern "C" ColumnUpdate scan_update_columns_u8;
extern "C" void scan_sauvola_pairs(const std::uint8_t* pixels, std::uint8_t* output,
                                   const std::uint32_t* sums, const std::uint32_t* squares,
                                   std::size_t window, std::size_t pairs, Moments* previous,
                                   double area, double k);
#endif

// Traverse centers in row-major order. Each row reuses the previous column sums.
class Rolling {
public:
    void reset(GrayView source, int window, bool with_squares);
    void begin_row(std::size_t y, ColumnUpdate* update = update_columns_cpp);
#ifdef SCANLITE_NEON
    // Starts after the replicated left boundary and returns the first unprocessed x.
    std::size_t sauvola_interior(const std::uint8_t* row, std::uint8_t* output, double k);
#endif
    Moments next(std::size_t x) {
        if (x > 0) {
            const auto left = x > radius_ ? x - radius_ - 1 : 0;
            const auto right = std::min(x + radius_, source_.width - 1);
            current_.sum = current_.sum - sums_[left] + sums_[right];
            if (with_squares_) {
                current_.squares = current_.squares - squares_[left] + squares_[right];
            }
        }
        return current_;
    }

    std::size_t bytes() const {
        return (sums_.capacity() + squares_.capacity()) * sizeof(std::uint32_t);
    }

private:
    GrayView source_{};
    std::size_t radius_ = 0;
    bool with_squares_ = false;
    std::vector<std::uint32_t> sums_;
    std::vector<std::uint32_t> squares_;
    Moments current_{};
};

// One workspace per pipeline, reused across passes and pages. Destination
// storage must be independent of the input view.
class Filters {
public:
    explicit Filters(Backend backend) : backend_(backend) {}
    void compensate(GrayView source, GrayImage& output, int window = 101);
    void sauvola(GrayView source, GrayImage& output, int window = 31, double k = 0.2);
    std::size_t bytes() const { return integral_.bytes() + rolling_.bytes(); }

private:
    template<class Transform>
    void apply(GrayView source, GrayImage& output, int window, bool with_squares,
               Transform transform, double k = 0);

    Backend backend_;
    Integral integral_;
    Rolling rolling_;
};

void validate_window(GrayView source, int window);

}  // namespace scanlite
