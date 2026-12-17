#include "scanlite/scanlite.h"
#include "filters.h"

#include <algorithm>
#include <cmath>
#include <iostream>
#include <limits>
#include <random>
#include <sstream>
#include <stdexcept>
#include <string>

using namespace scanlite;

static void check(bool ok, const std::string& message) {
    if (!ok) throw std::runtime_error(message);
}

template<class Function>
static void expect_error(Function run) {
    try {
        run();
    } catch (const std::exception&) {
        return;
    }
    throw std::runtime_error("invalid input was accepted");
}

// Independent oracle: visit every individual sample, including repeated edges.
static Moments direct(GrayView image, int x, int y, int window) {
    Moments result{};
    const int radius = window / 2;
    for (int dy = -radius; dy <= radius; ++dy) {
        const auto* row = image.row(std::clamp(y + dy, 0, int(image.height) - 1));
        for (int dx = -radius; dx <= radius; ++dx) {
            const int value = row[std::clamp(x + dx, 0, int(image.width) - 1)];
            result.sum += value;
            result.squares += value * value;
        }
    }
    return result;
}

static void check_windows(GrayView input, int window) {
    Integral table;
    table.reset(input, window, true);
    Rolling columns;
    columns.reset(input, window, true);
    const auto gray = compensate(input, window);
    const auto binary = sauvola(input, window);
    GrayImage output{};
    Filters filters(Backend::Rolling);
    filters.compensate(input, output, window);
    check(output.pixels == gray.pixels, "rolling compensation differs");
    filters.sauvola(input, output, window);
    check(output.pixels == binary.pixels, "rolling Sauvola differs");
    const double count = window * window;
    for (std::size_t y = 0; y < input.height; ++y) {
        columns.begin_row(y);
        for (std::size_t x = 0; x < input.width; ++x) {
            const auto actual = table.at(x, y);
            const auto rolled = columns.next(x);
            const auto expected = direct(input, x, y, window);
            check(rolled.sum == expected.sum && rolled.squares == expected.squares,
                  "rolling statistics mismatch at " + std::to_string(x) + "," + std::to_string(y));
            const auto pixel = input.row(y)[x];
            const double mean = expected.sum / count;
            const double variance = expected.squares / count - mean * mean;
            const auto cutoff = std::lrint(mean * (0.8 + std::sqrt(std::max(variance, 0.0)) / 640.0));
            const auto corrected = std::min(255L, std::lround(255.0 * pixel / std::max(1.0, mean)));
            if (actual.sum != expected.sum || actual.squares != expected.squares ||
                gray.view().row(y)[x] != corrected ||
                binary.view().row(y)[x] != (pixel > cutoff ? 255 : 0)) {
                std::cerr << "window " << window << " at (" << x << ", " << y << ") got "
                          << actual.sum << ", " << actual.squares << " expected "
                          << expected.sum << ", " << expected.squares << '\n';
                throw std::runtime_error("reference mismatch");
            }
        }
    }
}

static void test_windows() {
    std::mt19937 random(20261214);
    for (std::size_t width : {1, 2, 7, 15, 16, 17, 33}) {
        const auto stride = width + 5;
        std::vector<std::uint8_t> buffer(1 + 7 * stride, 0xa5);
        for (std::size_t y = 0; y < 7; ++y) {
            for (std::size_t x = 0; x < width; ++x) {
                buffer[1 + y * stride + x] = random() % 256;
            }
        }
        const auto original = buffer;
        const GrayView padded{buffer.data() + 1, width, 7, stride};
        for (int window : {3, 5, 31, 101}) check_windows(padded, window);
        check(buffer == original, "source or padding changed");
    }
    for (std::uint8_t pixel : {0, 1, 128, 255}) {
        GrayView one{&pixel, 1, 1, 1};
        check_windows(one, 255);
        check(otsu(one).pixels[0] == (pixel ? 255 : 0), "constant Otsu");
    }
    const std::uint8_t grid[] = {0, 255, 0, 255, 0, 255, 0, 255, 0};
    check_windows({grid, 3, 3, 3}, 3);
    const std::uint8_t three[] = {0, 1, 2};
    const GrayView row{three, 3, 1, 3};
    check(otsu(row).pixels == std::vector<std::uint8_t>{0, 255, 255}, "Otsu tie");
    for (int window : {-1, 1, 4, 257}) {
        expect_error([&] { sauvola(row, window); });
        expect_error([&] { Rolling().reset(row, window, true); });
    }
    expect_error([] { compensate({nullptr, 0, 0, 0}); });
    expect_error([&] { otsu({three, 3, 1, 2}); });
    expect_error([&] { otsu({three, 3, 2, std::numeric_limits<std::size_t>::max()}); });
}

static void test_shadow() {
    // A single-pixel pen stroke crosses a smooth lighting gradient.
    GrayImage page{256, 128, {}};
    for (std::size_t y = 0; y < page.height; ++y) {
        for (std::size_t x = 0; x < page.width; ++x) {
            const int background = 70 + 170 * x / (page.width - 1);
            page.pixels.push_back(y == 64 ? background / 3 : background);
        }
    }
    const auto enhanced = compensate(page.view());
    const auto binary = sauvola(enhanced.view());
    const auto global = otsu(page.view());
    check(global.view().row(40)[10] == 0, "expected shadow in global baseline");
    for (std::size_t x = 0; x < page.width; ++x) {
        check(binary.view().row(64)[x] == 0, "broken thin line");
        check(binary.view().row(63)[x] == 255, "background merged into line");
        check(binary.view().row(65)[x] == 255, "background merged into line");
    }
}

static void test_reuse() {
    Filters rolling(Backend::Rolling);
    Filters integral(Backend::Integral);
    GrayImage a{}, b{};
    std::mt19937 random(42);
    for (std::size_t height : {8, 130, 1}) {
        GrayImage page{53, height, {}};
        page.pixels.resize(page.width * page.height);
        for (auto& pixel : page.pixels) pixel = random() % 256;
        rolling.compensate(page.view(), a);
        integral.compensate(page.view(), b);
        check(a.pixels == b.pixels, "compensation workspace reuse");
        rolling.sauvola(page.view(), a);
        integral.sauvola(page.view(), b);
        check(a.pixels == b.pixels, "Sauvola workspace reuse");
        check(rolling.bytes() == 2 * page.width * sizeof(std::uint32_t), "column storage grew with height");
    }
}

static void test_pgm() {
    const std::uint8_t padded[] = {10, 35, 99, 0, 255, 99};
    std::stringstream stream;
    write_pgm(stream, {padded, 2, 2, 3});
    const auto image = read_pgm(stream);
    check(image.width == 2 && image.height == 2 &&
          image.pixels == std::vector<std::uint8_t>{10, 35, 0, 255}, "P5 round trip");
    std::istringstream text("P2\n# header\n3 1\n255\n0 127 # text\n255");
    check(read_pgm(text).pixels == std::vector<std::uint8_t>{0, 127, 255}, "P2 comments");
    for (const auto* bad : {"", "P6 1 1 255\nabc", "P5 0 1 255\n", "P5 1 2 255\nx",
                            "P2 1 1 65535\n1", "P2 2 1 255\n5", "P2 1 1 255\n256",
                            "P5 18446744073709551615 2 255\n", "P5 1 1 255"}) {
        std::istringstream input(bad);
        expect_error([&] { read_pgm(input); });
    }
}

int main() {
    try {
        test_windows();
        test_shadow();
        test_reuse();
        test_pgm();
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
