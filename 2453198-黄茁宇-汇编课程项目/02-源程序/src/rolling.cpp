#include "filters.h"

#include <algorithm>

namespace scanlite {

// Each column contains at most 255 samples. Even its sum of squares fits
// in uint32_t (255^3). The C++ horizontal running totals use uint64_t.
void update_columns_cpp(const std::uint8_t* leaving, const std::uint8_t* entering,
                        std::uint32_t* sums, std::uint32_t* squares, std::size_t width) {
    for (std::size_t x = 0; x < width; ++x) {
        const std::uint32_t old_value = leaving[x];
        const std::uint32_t new_value = entering[x];
        sums[x] = sums[x] - old_value + new_value;
        squares[x] = squares[x] - old_value * old_value + new_value * new_value;
    }
}

#ifdef SCANLITE_NEON
static_assert(sizeof(Moments) == 16 && offsetof(Moments, squares) == 8);

std::size_t Rolling::sauvola_interior(const std::uint8_t* row, std::uint8_t* output, double k) {
    const auto start = radius_ + 1;
    const auto window = 2 * radius_ + 1;
    const auto pairs = (source_.width - window) / 2;
    scan_sauvola_pairs(row + start, output + start, sums_.data(), squares_.data(),
                       window, pairs, &current_, double(window * window), k);
    return start + pairs * 2;
}
#endif

void Rolling::reset(GrayView source, int window, bool with_squares) {
    validate_window(source, window);
    source_ = source;
    radius_ = window / 2;
    with_squares_ = with_squares;
    sums_.assign(source.width, 0);
    if (with_squares) squares_.assign(source.width, 0);

    // Initialize the top window, counting replicated rows even on a 1x1 page.
    for (int dy = -window / 2; dy <= window / 2; ++dy) {
        const auto y = std::min<std::size_t>(std::max(dy, 0), source.height - 1);
        const auto* row = source.row(y);
        for (std::size_t x = 0; x < source.width; ++x) {
            sums_[x] += row[x];
            if (with_squares) squares_[x] += row[x] * row[x];
        }
    }
}

void Rolling::begin_row(std::size_t y, ColumnUpdate* update) {
    if (y > 0) {
        const auto* leaving = source_.row(y > radius_ ? y - radius_ - 1 : 0);
        const auto* entering = source_.row(std::min(y + radius_, source_.height - 1));
        if (with_squares_) {
            update(leaving, entering, sums_.data(), squares_.data(), source_.width);
        } else {
            for (std::size_t x = 0; x < source_.width; ++x) {
                sums_[x] = sums_[x] - leaving[x] + entering[x];
            }
        }
    }

    // At x = 0 the leftmost column contributes radius + 1 times.
    current_.sum = (radius_ + 1) * sums_[0];
    current_.squares = with_squares_ ? (radius_ + 1) * squares_[0] : 0;
    for (std::size_t dx = 1; dx <= radius_; ++dx) {
        const auto column = std::min(dx, source_.width - 1);
        current_.sum += sums_[column];
        if (with_squares_) current_.squares += squares_[column];
    }
}

}  // namespace scanlite
