#include "scanlite/scanlite.h"

#include <algorithm>
#include <array>
#include <charconv>
#include <cctype>
#include <istream>
#include <limits>
#include <ostream>
#include <stdexcept>
#include <string>

namespace scanlite {
namespace {

std::string token(std::istream& input) {
    while (input >> std::ws && input.peek() == '#') {
        input.ignore(std::numeric_limits<std::streamsize>::max(), '\n');
    }
    std::string value;
    for (int ch = input.peek(); ch != std::istream::traits_type::eof(); ch = input.peek()) {
        if (ch == '#' || std::isspace(ch)) break;
        if (value.size() >= 20) throw std::runtime_error("PGM token too long");
        value.push_back(static_cast<char>(input.get()));
    }
    if (value.empty()) throw std::runtime_error("missing PGM field or pixel");
    return value;
}

std::size_t number(std::istream& input) {
    const auto text = token(input);
    std::size_t value = 0;
    const auto end = text.data() + text.size();
    const auto result = std::from_chars(text.data(), end, value);
    if (result.ec != std::errc{} || result.ptr != end) {
        throw std::runtime_error("invalid PGM number");
    }
    return value;
}

}  // namespace

GrayImage read_pgm(std::istream& input) {
    const auto format = token(input);
    if (format != "P5" && format != "P2") {
        throw std::runtime_error("expected a P5 or P2 grayscale PGM");
    }
    const auto width = number(input);
    const auto height = number(input);
    GrayImage image{width, height, {}};
    if (!width || !height || height > image.pixels.max_size() / width) {
        throw std::runtime_error("invalid PGM dimensions");
    }
    if (number(input) != 255) throw std::runtime_error("expected PGM maxval 255");

    // Grow with the actual payload so a truncated header cannot force a huge allocation.
    const auto count = width * height;
    if (format == "P2") {
        for (std::size_t i = 0; i < count; ++i) {
            const auto value = number(input);
            if (value > 255) throw std::runtime_error("PGM pixel out of range");
            image.pixels.push_back(static_cast<std::uint8_t>(value));
        }
    } else {
        // Consume only the header separator. The first pixel may be whitespace or '#'.
        const int separator = input.get();
        if (!std::isspace(separator)) throw std::runtime_error("missing PGM raster separator");
        if (separator == '\r' && input.peek() == '\n') input.get();
        std::array<std::uint8_t, 16384> buffer;
        while (image.pixels.size() < count) {
            const auto size = std::min(buffer.size(), count - image.pixels.size());
            if (!input.read(reinterpret_cast<char*>(buffer.data()), size)) {
                throw std::runtime_error("truncated PGM raster");
            }
            image.pixels.insert(image.pixels.end(), buffer.begin(), buffer.begin() + size);
        }
    }
    return image;
}

void write_pgm(std::ostream& output, GrayView image) {
    image.validate();
    output << "P5\n" << image.width << ' ' << image.height << "\n255\n";
    for (std::size_t y = 0; y < image.height; ++y) {
        output.write(reinterpret_cast<const char*>(image.row(y)), image.width);
    }
    if (!output) throw std::runtime_error("cannot write PGM image");
}

}  // namespace scanlite
