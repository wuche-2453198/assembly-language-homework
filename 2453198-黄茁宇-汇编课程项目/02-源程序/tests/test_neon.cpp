#include "filters.h"
#include "perspective.h"

#include <algorithm>
#include <cmath>
#include <iostream>
#include <limits>
#include <random>
#include <stdexcept>
#include <sys/mman.h>
#include <unistd.h>

using namespace scanlite;

namespace {
// Assembly loads are invisible to ASan. Put the last byte against an unreadable page.
class Guard {
    const std::size_t size = sysconf(_SC_PAGESIZE);
    void* mapping = mmap(nullptr, 2 * size, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0);
public:
    Guard() {
        if (mapping == MAP_FAILED || mprotect(end(), size, PROT_NONE)) {
            throw std::runtime_error("cannot set up guard page");
        }
    }
    ~Guard() { munmap(mapping, 2 * size); }
    std::uint8_t* end() { return static_cast<std::uint8_t*>(mapping) + size; }
};

void warp() {
    scan_warp_rgba_pairs(nullptr, nullptr, 0, 0, 0, nullptr, 0);
    Guard src, dst;
    std::mt19937 rng(71208);
    for (std::size_t w = 2; w <= 97; ++w) {
        Raster r{w, 7, 4, std::vector<std::uint8_t>(w * 7 * 4)};
        for (auto& p : r.pixels) p = rng() % 256;
        const double right = w - 1;
        Corners full{{{0,0}, {right,0}, {right,6}, {0,6}}};
        auto expected = grayscale(r);
        const auto transform = projection(w, 7, full);
        auto* input = src.end() - r.pixels.size();
        auto* output = dst.end() - (w / 2) * 2;
        std::copy(r.pixels.begin(), r.pixels.end(), input);
        output[-1] = 0xa5;
        scan_warp_rgba_pairs(input, output, w, 7, w / 2, &transform, 1.0);
        if (output[-1] != 0xa5 || !std::equal(output, dst.end(), expected.view().row(6))) {
            throw std::runtime_error("guarded warp at last row");
        }
        for (int offset = 1; offset < 16; ++offset) {
            auto* start = input - offset;
            std::copy(r.pixels.begin(), r.pixels.end(), start);
            scan_warp_rgba_pairs(start, output-offset, w, 7, w / 2, &transform, 0);
            if (!std::equal(output-offset, dst.end()-offset, expected.view().row(0))) {
                throw std::runtime_error("unaligned warp");
            }
        }
        if (rectify(r, full, Warp::Accelerated).pixels != expected.pixels) {
            throw std::runtime_error("warp identity");
        }
        if (w < 4) continue;
        for (int j = 0; j < 20; ++j) {
            auto inset = [&] { return double(rng() % 200) / 1000; };
            const double reach = std::min(7.0, right);
            Corners q{{{reach*inset(), inset()}, {right-reach*inset(), inset()},
                       {right-reach*inset(), 6-inset()}, {reach*inset(), 6-inset()}}};
            if (rectify(r, q).pixels != rectify(r, q, Warp::Accelerated).pixels) {
                throw std::runtime_error("random warp differs from FP64 reference");
            }
        }
    }
}

void columns() {
    scan_update_columns_u8(nullptr, nullptr, nullptr, nullptr, 0);
    Guard a, b, c, d;
    std::mt19937 rng(123);
    for (std::size_t n = 1; n <= 129; ++n) {
        auto* old = a.end() - n;
        auto* next = b.end() - n;
        auto* sums = reinterpret_cast<std::uint32_t*>(c.end()) - n;
        auto* squares = reinterpret_cast<std::uint32_t*>(d.end()) - n;
        for (std::size_t i = 0; i < n; ++i) {
            old[i] = i % 3 == 0 ? 255 : rng() % 256;
            next[i] = i % 3 == 0 ? 0 : rng() % 256;
            sums[i] = old[i] * 255;
            squares[i] = sums[i] * old[i];
        }
        std::vector<std::uint32_t> s(sums, sums + n), q(squares, squares + n);
        for (auto* row : {old, next}) {
            update_columns_cpp(old, row, s.data(), q.data(), n);
            scan_update_columns_u8(old, row, sums, squares, n);
            if (!std::equal(s.begin(), s.end(), sums) || !std::equal(q.begin(), q.end(), squares)) {
                throw std::runtime_error("guarded column update mismatch");
            }
        }
        for (int off = 0; off < 16; ++off) {
            std::vector<std::uint8_t> input(2 * n + 48, 0xa5);
            auto* left = input.data() + off;
            auto* right = input.data() + n + 31 - off;
            std::copy_n(old, n, left);
            std::copy_n(next, n, right);
            const auto before = input;
            std::vector<std::uint32_t> u(n + 8, 0xdeadbeef), v = u;
            const auto start = 1 + off % 4;
            for (std::size_t x = 0; x < n; ++x) {
                u[start + x] = left[x];
                v[start + x] = left[x] * left[x];
            }
            scan_update_columns_u8(left, right, u.data() + start, v.data() + start, n);
            for (std::size_t x = 0; x < n; ++x) {
                if (u[start + x] != right[x] || v[start + x] != unsigned(right[x] * right[x])) {
                    throw std::runtime_error("unaligned column update mismatch");
                }
                u[start + x] = v[start + x] = 0xdeadbeef;
            }
            if (before != input || u != v || !std::all_of(u.begin(), u.end(),
                    [](auto value) { return value == 0xdeadbeef; })) {
                throw std::runtime_error("modified input or padding");
            }
        }
    }
}

void guarded_pairs() {
    scan_sauvola_pairs(nullptr, nullptr, nullptr, nullptr, 0, 0, nullptr, 0, 0);
    Guard a, b, c, d;
    std::mt19937 rng(321);
    for (std::size_t window : {3, 31, 255}) {
        const auto area = double(window * window);
        for (std::size_t count : {2, 4, 14, 16, 18, 66}) {
            auto* src = a.end() - count;
            auto* dst = b.end() - count;
            auto* sums = reinterpret_cast<std::uint32_t*>(c.end()) - window - count;
            auto* squares = reinterpret_cast<std::uint32_t*>(d.end()) - window - count;
            Moments current{};
            for (std::size_t i = 0; i < window + count; ++i) {
                const unsigned p = i < window ? 255 : rng() % 256;
                sums[i] = p * window;
                squares[i] = p * p * window;
                if (i < window) {
                    current.sum += sums[i];
                    current.squares += squares[i];
                }
            }
            for (std::size_t i = 0; i < count; ++i) src[i] = rng() % 256;
            auto expected = current;
            dst[-1] = 0x5a;
            scan_sauvola_pairs(src, dst, sums, squares, window, count / 2, &current, area, 0.2);
            for (std::size_t i = 0; i < count; ++i) {
                expected.sum = expected.sum - sums[i] + sums[i + window];
                expected.squares = expected.squares - squares[i] + squares[i + window];
                const double mean = expected.sum / area;
                const double sd = std::sqrt(std::max(0.0, std::fma(-mean, mean, expected.squares / area)));
                const double cutoff = std::nearbyint(mean * std::fma(.2, sd / 128 - 1, 1.));
                if (dst[i] != (src[i] > cutoff ? 255 : 0)) throw std::runtime_error("pair mismatch");
            }
            if (dst[-1] != 0x5a || current.sum != expected.sum || current.squares != expected.squares) {
                throw std::runtime_error("unexpected prefix or final window statistics");
            }
        }
    }
}

void adjustable_threshold() {
    std::mt19937 rng(710);
    std::vector<std::uint8_t> pixels(322 * 19);
    for (auto& p : pixels) p = rng() % 256;
    GrayView page{pixels.data() + 1, 319, 19, 322};
    GrayImage expected{}, actual{};
    for (double k : {0., 0.05, 0.14, 0.37, 0.50, 1.}) {
        for (int window : {3, 45, 127, 255}) {
            Filters(Backend::Integral).sauvola(page, expected, window, k);
            for (auto b : {Backend::Rolling, Backend::Columns, Backend::Neon}) {
                Filters(b).sauvola(page, actual, window, k);
                if (actual.pixels != expected.pixels) throw std::runtime_error("adjustable k mismatch");
            }
        }
    }
    for (double k : {-0.01, 1.01, std::numeric_limits<double>::quiet_NaN()}) {
        try {
            Filters(Backend::Neon).sauvola(page, actual, 31, k);
            throw std::runtime_error("invalid k accepted");
        } catch (const std::invalid_argument&) {}
    }
}

void pages() {
    std::mt19937 rng(456);
    for (int window : {3, 5, 31, 101, 255}) {
        for (std::size_t w : {1, 8, 9, 16, 32, 33, 34, 65, 202, 257, 513}) {
            const auto stride = w + 9;
            std::vector<std::uint8_t> pixels(17 * stride + 1, 0xa5);
            GrayView page{pixels.data() + 1, w, 17, stride};
            for (int mode : {0, 1, 2}) {
                for (std::size_t y = 0; y < page.height; ++y) {
                    for (std::size_t x = 0; x < w; ++x) {
                        pixels[1 + y * stride + x] = mode == 0 ? 255 : mode == 1 ? rng() % 256 :
                                                        ((x + y) % 2 ? 0 : 255);
                    }
                }
                const auto expected = sauvola(page, window);
                GrayImage result{};
                for (auto backend : {Backend::Columns, Backend::Neon}) {
                    Filters(backend).sauvola(page, result, window);
                    for (std::size_t i = 0; i < result.pixels.size(); ++i) {
                        if (result.pixels[i] == expected.pixels[i]) continue;
                        Integral table;
                        table.reset(page, window, true);
                        auto m = table.at(i % w, i / w);
                        double area = window * window, mean = m.sum / area;
                        double sd = std::sqrt(std::max(0.0, std::fma(-mean, mean, m.squares / area)));
                        std::cerr << "x=" << i % w << " y=" << i / w << " S=" << m.sum
                                  << " Q=" << m.squares << " T=" << mean * std::fma(.2, sd/128-1, 1.)
                                  << " pixel=" << int(page.row(i / w)[i % w]) << '\n';
                        throw std::runtime_error("NEON binary mismatch");
                    }
                }
            }
        }
    }
}
}  // namespace

int main() {
    try {
        columns();
        warp();
        guarded_pairs();
        adjustable_threshold();
        pages();
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
