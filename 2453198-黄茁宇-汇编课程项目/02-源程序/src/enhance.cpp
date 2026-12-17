#include "scanlite/scanlite.h"
#include "filters.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <stdexcept>

namespace scanlite {

void GrayView::validate() const {
    if (!data || width == 0 || height == 0 || stride < width) {
        throw std::invalid_argument("invalid grayscale image or stride");
    }
    if (height - 1 > (std::numeric_limits<std::size_t>::max() - width) / stride) {
        throw std::overflow_error("image span overflow");
    }
}

void validate_window(GrayView source, int window) {
    source.validate();
    if (window < 3 || window > 255 || window % 2 == 0) {
        throw std::invalid_argument("window must be odd and in [3, 255]");
    }
}

void Integral::reset(GrayView source, int window, bool with_squares) {
    validate_window(source, window);
    side_ = window;
    const auto radius = side_ / 2;
    // Bound both padded allocation arithmetic and the largest possible prefix.
    constexpr auto max_cells = std::numeric_limits<std::uint64_t>::max() / (255 * 255);
    if (source.width > max_cells - side_ || source.height > max_cells - side_) {
        throw std::overflow_error("padded dimensions overflow");
    }
    pitch_ = source.width + side_;
    const auto rows = source.height + side_;
    if (rows > max_cells / pitch_) {
        throw std::overflow_error("integral image overflow");
    }
    const auto cells = rows * pitch_;
    square_offset_ = with_squares ? cells : 0;
    const auto required = cells + square_offset_;
    if (required > table_.size()) {
        // Release the old buffer before allocating larger tables.
        table_ = std::vector<std::uint64_t>();
        table_.resize(required);
    }
    auto* sums = table_.data();
    auto* square_sums = sums + square_offset_;
    std::fill_n(sums, pitch_, 0);
    if (with_squares) std::fill_n(square_sums, pitch_, 0);

    for (std::size_t y = 0; y < rows - 1; ++y) {
        const auto sy = std::clamp(y, radius, radius + source.height - 1) - radius;
        const auto* row = source.row(sy);
        sums[(y + 1) * pitch_] = 0;
        if (with_squares) square_sums[(y + 1) * pitch_] = 0;
        std::uint64_t sum = 0;
        std::uint64_t squares = 0;
        for (std::size_t x = 0; x < pitch_ - 1; ++x) {
            const auto sx = std::clamp(x, radius, radius + source.width - 1) - radius;
            const auto value = row[sx];
            const auto index = (y + 1) * pitch_ + x + 1;
            sum += value;
            sums[index] = sums[index - pitch_] + sum;
            if (with_squares) {
                squares += value * value;
                square_sums[index] = square_sums[index - pitch_] + squares;
            }
        }
    }
}

Moments Integral::at(std::size_t x, std::size_t y) const {
    const auto top = y * pitch_ + x;
    const auto bottom = top + side_ * pitch_;
    auto rectangle = [&](const std::uint64_t* table) {
        return (table[bottom + side_] - table[bottom]) - (table[top + side_] - table[top]);
    };
    return {rectangle(table_.data()), square_offset_ ? rectangle(table_.data() + square_offset_) : 0};
}

template<class Transform>
void Filters::apply(GrayView source, GrayImage& output, int window, bool with_squares,
                    Transform transform, double k) {
    if (backend_ == Backend::Integral) {
        integral_.reset(source, window, with_squares);
    } else {
        rolling_.reset(source, window, with_squares);
    }
    output.pixels.resize(source.width * source.height);
    output.width = source.width;
    output.height = source.height;
    ColumnUpdate* update = update_columns_cpp;
#ifdef SCANLITE_NEON
    if (backend_ == Backend::Columns || backend_ == Backend::Neon) update = scan_update_columns_u8;
#endif
    for (std::size_t y = 0; y < source.height; ++y) {
        const auto* row = source.row(y);
        auto* destination = output.pixels.data() + y * source.width;
        if (backend_ == Backend::Integral) {
            for (std::size_t x = 0; x < source.width; ++x) {
                destination[x] = transform(row[x], integral_.at(x, y));
            }
            continue;
        }
        rolling_.begin_row(y, update);
        std::size_t x = 0;
#ifdef SCANLITE_NEON
        if (with_squares && backend_ == Backend::Neon && source.width >= std::size_t(window) + 2) {
            for (; x <= std::size_t(window / 2); ++x) {
                destination[x] = transform(row[x], rolling_.next(x));
            }
            x = rolling_.sauvola_interior(row, destination, k);
        }
#endif
        for (; x < source.width; ++x) {
            destination[x] = transform(row[x], rolling_.next(x));
        }
    }
}

void Filters::compensate(GrayView source, GrayImage& output, int window) {
    const double count = static_cast<double>(window) * window;
    apply(source, output, window, false, [count](std::uint8_t pixel, Moments stats) {
        const double background = stats.sum / count;
        const double corrected = 255.0 * pixel / std::max(background, 1.0);
        return static_cast<std::uint8_t>(std::min(255.0, std::round(corrected)));
    });
}

void Filters::sauvola(GrayView source, GrayImage& output, int window, double k) {
    if (!(k >= 0 && k <= 1)) throw std::invalid_argument("k must be in [0,1]");
    const double count = static_cast<double>(window) * window;
    apply(source, output, window, true, [count,k](std::uint8_t pixel, Moments stats) {
        const double mean = stats.sum / count;
        const double variance = std::max(0.0, std::fma(-mean, mean, stats.squares / count));
        const double threshold = mean * std::fma(k, std::sqrt(variance) / 128.0 - 1.0, 1.0);
        // Default IEEE rounding mode breaks ties toward the even integer.
        const double rounded = std::clamp(std::nearbyint(threshold), 0.0, 255.0);
        return pixel > rounded ? 255 : 0;
    }, k);
}

GrayImage compensate(GrayView source, int window) {
    GrayImage result{};
    Filters(Backend::Integral).compensate(source, result, window);
    return result;
}

GrayImage sauvola(GrayView source, int window) {
    GrayImage result{};
    Filters(Backend::Integral).sauvola(source, result, window);
    return result;
}

GrayImage otsu(GrayView source) {
    source.validate();
    std::array<std::size_t, 256> histogram{};
    for (std::size_t y = 0; y < source.height; ++y) {
        const auto* row = source.row(y);
        for (std::size_t x = 0; x < source.width; ++x) {
            ++histogram[row[x]];
        }
    }

    const auto count = source.width * source.height;
    long double total = 0;
    for (std::size_t i = 0; i < histogram.size(); ++i) {
        total += static_cast<long double>(i) * histogram[i];
    }
    std::size_t left = 0;
    long double left_sum = 0;
    long double best = -1;
    std::size_t threshold = 0;
    for (std::size_t i = 0; i < histogram.size(); ++i) {
        left += histogram[i];
        left_sum += static_cast<long double>(i) * histogram[i];
        if (left == 0) continue;
        if (left == count) break;
        // Between-class variance times a constant. Keep the first maximizer.
        const long double delta = left_sum * count - total * left;
        const long double score = delta * delta / left / (count - left);
        if (score > best) {
            best = score;
            threshold = i;
        }
    }

    GrayImage result{source.width, source.height, {}};
    result.pixels.reserve(count);
    for (std::size_t y = 0; y < source.height; ++y) {
        const auto* row = source.row(y);
        for (std::size_t x = 0; x < source.width; ++x) {
            result.pixels.push_back(row[x] > threshold ? 255 : 0);
        }
    }
    return result;
}

}  // namespace scanlite
