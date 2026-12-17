#include "image_io.h"

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>

#include <array>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <stdexcept>

namespace fs = std::filesystem;
using namespace scanlite;

static void check(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}

// Create a lossless RGBA page or a JPEG with four distinct corner tones.
static void fixture(const fs::path& path, int orientation) {
    std::array<std::uint8_t, 48 * 32 * 4> pixels{};
    const std::uint8_t tones[] = {16, 80, 144, 224};
    for (int y = 0; y < 32; ++y) {
        for (int x = 0; x < 48; ++x) {
            auto* p = pixels.data() + (y * 48 + x) * 4;
            p[0] = p[1] = p[2] = tones[2 * (y / 16) + x / 24];
            p[3] = 255;
        }
    }
    if (!orientation) {
        pixels[0] = pixels[1] = pixels[2] = pixels[3] = 0;
        pixels[4] = 255;
        pixels[5] = pixels[6] = 0;
    }
    auto space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    auto context = CGBitmapContextCreate(pixels.data(), 48, 32, 8, 48 * 4, space,
                                         kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    auto image = CGBitmapContextCreateImage(context);
    auto bytes = CFDataCreateMutable(nullptr, 0);
    auto type = orientation ? CFSTR("public.jpeg") : CFSTR("public.png");
    auto encoder = CGImageDestinationCreateWithData(bytes, type, 1, nullptr);
    auto options = CFDictionaryCreateMutable(nullptr, 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    if (orientation) {
        auto tag = CFNumberCreate(nullptr, kCFNumberIntType, &orientation);
        CFDictionarySetValue(options, kCGImagePropertyOrientation, tag);
        CFRelease(tag);
    }
    CGImageDestinationAddImage(encoder, image, options);
    const bool ok = CGImageDestinationFinalize(encoder);
    std::ofstream file(path, std::ios::binary);
    file.write(reinterpret_cast<const char*>(CFDataGetBytePtr(bytes)), CFDataGetLength(bytes));
    file.close();
    CFRelease(options);
    CFRelease(encoder);
    CFRelease(bytes);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    check(ok && file.good(), "cannot generate image fixture");
}

static void check_images(const fs::path& dir) {
    // Corner order is top left, top right, bottom left, bottom right.
    const int expected[8][4] = {
        {16, 80, 144, 224}, {80, 16, 224, 144}, {224, 144, 80, 16}, {144, 224, 16, 80},
        {16, 144, 80, 224}, {144, 16, 224, 80}, {224, 80, 144, 16}, {80, 224, 16, 144}
    };
    for (int code = 1; code <= 8; ++code) {
        const auto path = dir / (std::to_string(code) + ".JPG");
        fixture(path, code);
        const auto page = read_page(path);
        const auto view = page.gray.view();
        check(view.width == (code < 5 ? 48 : 32) && view.height == (code < 5 ? 32 : 48),
              "wrong EXIF dimensions");
        for (int corner = 0; corner < 4; ++corner) {
            const int actual = view.row(corner < 2 ? 4 : view.height - 5)[corner % 2 ? view.width - 5 : 4];
            if (std::abs(actual - expected[code - 1][corner]) > 3) {
                std::cerr << "EXIF " << code << " corner " << corner << " got " << actual << '\n';
                throw std::runtime_error("wrong EXIF orientation");
            }
        }
    }

    const auto path = dir / "透明背景.png";
    fixture(path, 0);
    const auto png = read_page(path);
    check(png.gray.pixels[0] == 255 && png.gray.pixels[1] == 77, "alpha or RGB weights");
    write_page(dir / "out.png", png.gray.view(), Format::Png);
    check(read_page(dir / "out.png").gray.pixels == png.gray.pixels, "PNG grayscale round trip");

    fs::resize_file(path, 24);
    try {
        read_page(path);
    } catch (const std::runtime_error&) {
        return;
    }
    throw std::runtime_error("truncated PNG accepted");
}

int main() {
    char name[] = "scanlite-io-XXXXXX";
    if (!mkdtemp(name)) return 1;
    try {
        check_images(name);
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        fs::remove_all(name);
        return 1;
    }
    fs::remove_all(name);
}
