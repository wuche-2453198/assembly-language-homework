#include "filters.h"
#include "image_io.h"

#include <array>
#include <chrono>
#include <filesystem>
#include <iomanip>
#include <iostream>
#include <optional>
#include <sstream>
#include <stdexcept>
#include <string_view>
#include <sys/resource.h>

namespace fs = std::filesystem;
using Clock = std::chrono::steady_clock;
using namespace scanlite;

namespace {

struct Options {
    fs::path input;
    fs::path output;
    Backend backend = Backend::Rolling;
    std::optional<Format> format;
    bool detect = false;
    bool save_gray = false;
    std::optional<Corners> corners;
};

Options parse_arguments(int argc, char** argv) {
    if (argc < 3) {
        throw std::invalid_argument("Usage: scanlite input new-output-directory "
                                    "[--backend rolling|integral|neon] [--format png|pgm] [--save-gray] "
                                    "[--corners auto|x0,y0,x1,y1,x2,y2,x3,y3]");
    }
    Options options;
    options.input = argv[1];
    options.output = argv[2];
    for (int i = 3; i < argc;) {
        const std::string_view flag = argv[i++];
        if (flag == "--save-gray" && !options.save_gray) {
            options.save_gray = true;
            continue;
        }
        if (i == argc) throw std::invalid_argument("missing option value");
        const std::string_view value = argv[i++];
        if (flag == "--backend" && value == "rolling") options.backend = Backend::Rolling;
        else if (flag == "--backend" && value == "integral") options.backend = Backend::Integral;
#ifdef SCANLITE_NEON
        else if (flag == "--backend" && value == "neon") options.backend = Backend::Neon;
#endif
        else if (flag == "--format" && value == "png") options.format = Format::Png;
        else if (flag == "--format" && value == "pgm") options.format = Format::Pgm;
        else if (flag == "--corners" && !options.detect && !options.corners) {
            if (value == "auto") {
                options.detect = true;
                continue;
            }
            Corners q{};
            std::istringstream input{std::string(value)};
            for (int j = 0; j < 4; ++j) {
                if ((j && input.get() != ',') || !(input >> q[j].x) || input.get() != ',' ||
                    !(input >> q[j].y)) throw std::invalid_argument("expected four comma-separated x,y pairs");
            }
            if (input.peek() != EOF) throw std::invalid_argument("extra corner data");
            options.corners = q;
        }
        else throw std::invalid_argument("invalid option: " + std::string(flag) + " " + std::string(value));
    }
    return options;
}

void save(const fs::path& folder, Format format, const GrayImage& enhanced,
          const GrayImage& binary, const GrayImage& raw_binary, const GrayImage& global,
          const GrayImage* gray) {
    const std::string suffix = format == Format::Png ? ".png" : ".pgm";
    const std::array<fs::path, 5> paths{folder / ("enhanced" + suffix), folder / ("binary" + suffix),
                                       folder / ("sauvola" + suffix), folder / ("otsu" + suffix),
                                       folder / ("gray" + suffix)};
    if (!fs::create_directory(folder)) throw std::runtime_error("output directory already exists");
    try {
        write_page(paths[0], enhanced.view(), format);
        write_page(paths[1], binary.view(), format);
        write_page(paths[2], raw_binary.view(), format);
        write_page(paths[3], global.view(), format);
        if (gray) write_page(paths[4], gray->view(), format);
    } catch (...) {
        std::error_code ignored;
        for (const auto& path : paths) fs::remove(path, ignored);
        fs::remove(folder, ignored);
        throw;
    }
}

double ms(Clock::time_point start, Clock::time_point end) {
    return std::chrono::duration<double, std::milli>(end - start).count();
}

void scan(const Options& options) {
    if (fs::exists(options.output)) throw std::runtime_error("output directory already exists");
    const auto start = Clock::now();
    auto raster = read_raster(options.input);
    const auto format = options.format.value_or(raster.channels == 1 ? Format::Pgm : Format::Png);
    const auto decoded = Clock::now();
    auto corners = options.detect ? detect_page(raster) : options.corners;
    if (options.detect && !corners) throw std::runtime_error("no page detected, supply manual corners or omit --corners");
    const auto detected = Clock::now();
    Warp warp = Warp::Reference;
#ifdef SCANLITE_NEON
    if (options.backend == Backend::Neon) warp = Warp::Accelerated;
#endif
    auto gray = corners ? rectify(raster, *corners, warp) : grayscale(raster);
    const auto projected = Clock::now();
    raster = {};
    const auto input = gray.view();
    const auto ready = Clock::now();
    Filters filters(options.backend);
    GrayImage enhanced{}, binary{}, raw_binary{};
    filters.compensate(input, enhanced);
    const auto corrected = Clock::now();
    const auto background_bytes = filters.bytes();
    filters.sauvola(enhanced.view(), binary);
    const auto thresholded = Clock::now();
    filters.sauvola(input, raw_binary);
    const auto local = Clock::now();
    const auto global = otsu(input);
    const auto processed = Clock::now();
    save(options.output, format, enhanced, binary, raw_binary, global, options.save_gray ? &gray : nullptr);
    const auto saved = Clock::now();

    std::cout << "ScanLite " << input.width << "x" << input.height << " -> " << options.output
              << "\nbackend=" << (options.backend == Backend::Rolling ? "rolling" :
                                   options.backend == Backend::Integral ? "integral" : "neon")
              << " background=101 window=31 k=0.2 R=128\n"
              << std::fixed << std::setprecision(3)
              << "decode_ms=" << ms(start, decoded) << " detect_ms=" << ms(decoded, detected)
              << " warp_gray_ms=" << ms(detected, projected) << " compensate_ms=" << ms(ready, corrected)
              << " binary_ms=" << ms(corrected, thresholded) << " sauvola_ms=" << ms(thresholded, local)
              << " otsu_ms=" << ms(local, processed) << " write_ms=" << ms(processed, saved)
              << " total_ms=" << ms(start, saved)
              << "\nbackground_workspace_bytes=" << background_bytes
              << " peak_workspace_bytes=" << filters.bytes()
              << " input_bytes=" << input.width * input.height
              << " output_bytes=" << (options.save_gray ? 5 : 4) * input.width * input.height;
    rusage usage{};
    if (getrusage(RUSAGE_SELF, &usage) == 0) {
        std::cout << " process_peak_rss_bytes=" << usage.ru_maxrss;  // Darwin reports bytes.
    }
    std::cout << '\n';
    if (corners) {
        std::cout << "corners=" << std::defaultfloat << std::setprecision(17);
        for (int i = 0; i < 4; ++i) {
            std::cout << (i ? "," : "") << (*corners)[i].x << ',' << (*corners)[i].y;
        }
        std::cout << '\n';
    }
}

}  // namespace

int main(int argc, char** argv) {
    try {
        scan(parse_arguments(argc, argv));
    } catch (const std::invalid_argument& error) {
        std::cerr << "scanlite: " << error.what() << '\n';
        return 2;
    } catch (const std::exception& error) {
        std::cerr << "scanlite: " << error.what() << '\n';
        return 1;
    }
}
