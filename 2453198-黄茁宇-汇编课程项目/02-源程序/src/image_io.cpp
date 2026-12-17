#include "image_io.h"

#include <Accelerate/Accelerate.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>

#include <fstream>
#include <algorithm>
#include <memory>
#include <stdexcept>
#include <type_traits>

namespace scanlite {
namespace {

// Own the +1 references returned by Core Foundation's Create/Copy functions.
template<class T>
auto own(T object) {
    if (!object) throw std::runtime_error("ImageIO could not open or process the image");
    return std::unique_ptr<std::remove_pointer_t<T>, decltype(&CFRelease)>(object, CFRelease);
}

auto file_url(const std::filesystem::path& path) {
    const auto absolute = std::filesystem::absolute(path).string();
    return own(CFURLCreateFromFileSystemRepresentation(
        nullptr, reinterpret_cast<const UInt8*>(absolute.data()), absolute.size(), false));
}

int orientation(CGImageSourceRef source) {
    auto properties = own(CGImageSourceCopyPropertiesAtIndex(source, 0, nullptr));
    const auto value = CFDictionaryGetValue(properties.get(), kCGImagePropertyOrientation);
    int code = 1;
    if (value && CFGetTypeID(value) == CFNumberGetTypeID()) {
        CFNumberGetValue(static_cast<CFNumberRef>(value), kCFNumberIntType, &code);
    }
    return code >= 1 && code <= 8 ? code : 1;
}

Raster decode(CGImageRef image, int direction) {
    const auto width = CGImageGetWidth(image);
    const auto height = CGImageGetHeight(image);
    std::vector<std::uint8_t> rgba;
    if (!width || !height || width > rgba.max_size() / 4 / height) {
        throw std::runtime_error("invalid image dimensions");
    }
    rgba.resize(width * height * 4);
    auto space = own(CGColorSpaceCreateWithName(kCGColorSpaceSRGB));
    // A bitmap-context draw cached full-size conversions across otherwise independent pages.
    // Request premultiplied sRGB directly in our packed buffer, then composite on white.
    vImage_CGImageFormat format{8, 32, space.get(), kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big,
                                0, nullptr, kCGRenderingIntentDefault};
    vImage_Buffer buffer{rgba.data(), height, width, width * 4};
    if (vImageBuffer_InitWithCGImage(&buffer, &format, nullptr, image, kvImageNoAllocate) != kvImageNoError) {
        throw std::runtime_error("cannot convert image to RGBA");
    }
    for (std::size_t i = 0; i < rgba.size(); i += 4) {
        const int white = 255 - rgba[i + 3];
        if (white == 0) continue;
        for (int c = 0; c < 3; ++c) rgba[i + c] = std::min(255, rgba[i + c] + white);
        rgba[i + 3] = 255;
    }

    // Keep the editor, detector and resampler in the same oriented pixel space.
    if (direction == 1) return {width, height, 4, std::move(rgba)};
    const bool transpose = direction >= 5;
    const bool flip_x = direction == 2 || direction == 3 || direction == 6 || direction == 7;
    const bool flip_y = direction == 3 || direction == 4 || direction == 7 || direction == 8;
    Raster result{transpose ? height : width, transpose ? width : height, 4, {}};
    result.pixels.resize(rgba.size());
    for (std::size_t y = 0; y < height; ++y) {
        const auto* pixel = rgba.data() + y * width * 4;
        for (std::size_t x = 0; x < width; ++x, pixel += 4) {
            const auto u = transpose ? y : x;
            const auto v = transpose ? x : y;
            const auto dx = flip_x ? result.width - 1 - u : u;
            const auto dy = flip_y ? result.height - 1 - v : v;
            std::copy_n(pixel, 4, result.pixels.data() + 4 * (dy * result.width + dx));
        }
    }
    return result;
}

}  // namespace

Raster read_raster(const std::filesystem::path& path) {
    std::ifstream input(path, std::ios::binary);
    if (!input) throw std::runtime_error("cannot open " + path.string());
    const int first = input.peek();
    if (first != 0xff && first != 0x89) {
        auto pgm = read_pgm(input);
        return {pgm.width, pgm.height, 1, std::move(pgm.pixels)};
    }
    auto url = file_url(path);
    auto source = own(CGImageSourceCreateWithURL(url.get(), nullptr));
    const auto type = CGImageSourceGetType(source.get());
    if (!type || (!CFEqual(type, CFSTR("public.jpeg")) && !CFEqual(type, CFSTR("public.png")))) {
        throw std::runtime_error("expected a JPEG, PNG or PGM image");
    }
    // Each source is drawn once. Avoid retaining decoded full-size images across a batch.
    const void* keys[] = {kCGImageSourceShouldCache};
    const void* values[] = {kCFBooleanFalse};
    auto options = own(CFDictionaryCreate(nullptr, keys, values, 1,
                                         &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks));
    auto image = own(CGImageSourceCreateImageAtIndex(source.get(), 0, options.get()));
    auto raster = decode(image.get(), orientation(source.get()));
    if (CGImageSourceGetStatusAtIndex(source.get(), 0) != kCGImageStatusComplete) {
        throw std::runtime_error("incomplete input image");
    }
    return raster;
}

Page read_page(const std::filesystem::path& path) {
    auto raster = read_raster(path);
    if (raster.channels == 1) {
        return {{raster.width, raster.height, std::move(raster.pixels)}, Format::Pgm};
    }
    return {grayscale(raster), Format::Png};
}

void write_page(const std::filesystem::path& path, GrayView image, Format format) {
    image.validate();
    if (format == Format::Pgm) {
        std::ofstream file(path, std::ios::binary);
        write_pgm(file, image);
        file.close();
        if (!file) throw std::runtime_error("cannot finish " + path.string());
        return;
    }

    auto url = file_url(path);
    auto target = own(CGImageDestinationCreateWithURL(url.get(), CFSTR("public.png"), 1, nullptr));
    auto space = own(CGColorSpaceCreateDeviceGray());
    const auto span = (image.height - 1) * image.stride + image.width;
    auto provider = own(CGDataProviderCreateWithData(nullptr, image.data, span, nullptr));
    auto gray = own(CGImageCreate(image.width, image.height, 8, 8, image.stride, space.get(),
                                   kCGImageAlphaNone, provider.get(), nullptr, false,
                                   kCGRenderingIntentDefault));
    CGImageDestinationAddImage(target.get(), gray.get(), nullptr);
    if (!CGImageDestinationFinalize(target.get())) {
        throw std::runtime_error("cannot write " + path.string());
    }
}

}  // namespace scanlite
