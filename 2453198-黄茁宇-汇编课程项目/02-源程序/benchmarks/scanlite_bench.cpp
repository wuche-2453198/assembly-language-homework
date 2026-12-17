#include "filters.h"
#include "image_io.h"

#include <chrono>
#include <iostream>
#include <optional>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>

using namespace scanlite;
using Clock = std::chrono::steady_clock;

namespace {

std::uint64_t digest(const GrayImage& image) {
    std::uint64_t hash = 14695981039346656037ULL;
    for (auto pixel : image.pixels) {
        hash ^= pixel;
        hash *= 1099511628211ULL;
    }
    return hash;
}

struct Pipeline {
    explicit Pipeline(Backend backend) : filters(backend) {}

    void run(GrayView input) {
        const auto start = Clock::now();
        filters.compensate(input, enhanced);
        const auto middle = Clock::now();
        filters.sauvola(enhanced.view(), binary);
        const auto end = Clock::now();
        compensate_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(middle - start).count();
        binary_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(end - middle).count();
    }

    Filters filters;
    GrayImage enhanced{}, binary{};
    std::int64_t compensate_ns = 0;
    std::int64_t binary_ns = 0;
};

void measure(const GrayImage& page, Backend candidate, const char* name) {
    const auto input_hash = digest(page);
    Pipeline other(candidate);
    Pipeline rolling(Backend::Rolling);
    // Prime the reusable workspace and both destinations before warm-up.
    other.run(page.view());
    rolling.run(page.view());
    const auto other_first_ns = other.compensate_ns + other.binary_ns;
    const auto rolling_first_ns = rolling.compensate_ns + rolling.binary_ns;
    std::cout << "input_fnv64,width,height,stride,background,window,k,R,round,order,backend,"
                 "first_call_ns,compensate_ns,binary_ns,total_ns,workspace_bytes,enhanced_fnv64,binary_fnv64\n";
    for (int i = -10; i < 50; ++i) {
        auto& first = i % 2 == 0 ? other : rolling;
        auto& second = i % 2 == 0 ? rolling : other;
        first.run(page.view());
        second.run(page.view());
        if (first.enhanced.pixels != second.enhanced.pixels || first.binary.pixels != second.binary.pixels) {
            throw std::runtime_error("candidate and rolling outputs differ");
        }
        if (i < 0) continue;
        const auto enhanced_hash = digest(first.enhanced);
        const auto binary_hash = digest(first.binary);
        int order = 0;
        for (auto* pipeline : {&first, &second}) {
            std::cout << input_hash << ',' << page.width << ',' << page.height << ',' << page.width
                      << ",101,31,0.2,128," << i + 1 << ',' << ++order << ','
                      << (pipeline == &other ? name : "rolling") << ','
                      << (pipeline == &other ? other_first_ns : rolling_first_ns) << ','
                      << pipeline->compensate_ns << ',' << pipeline->binary_ns << ','
                      << pipeline->compensate_ns + pipeline->binary_ns << ','
                      << pipeline->filters.bytes() << ',' << enhanced_hash << ',' << binary_hash << '\n';
        }
    }
}

#ifdef SCANLITE_NEON
void measure_geometry(const Raster& input, bool stages, const std::optional<Corners>& fixed) {
    if (stages && input.channels != 4) throw std::invalid_argument("--stages requires a color JPEG/PNG");
    Pipeline cpp(Backend::Rolling), columns(Backend::Columns), pairs(Backend::Neon), neon(Backend::Neon);
    struct Path { Pipeline* pipeline; Warp warp; const char* name; };
    Path paths[] = {{&cpp, Warp::Reference, "rolling"}, {&columns, Warp::Reference, "columns"},
                    {&pairs, Warp::Reference, "pairs"}, {&neon, Warp::Accelerated, "neon"}};
    const int count = stages ? 4 : 2;
    const auto check = fixed ? fixed : detect_page(input);
    if (!check) throw std::runtime_error("no page detected");
    const auto reference = rectify(input, *check);
    cpp.run(reference.view());
    const auto enhanced = cpp.enhanced, binary = cpp.binary;
    std::cout << "width,height,channels,round,order,backend,output_width,output_height,"
                 "detect_ns,warp_gray_ns,compensate_ns,binary_ns,total_ns,workspace_bytes,"
                 "enhanced_fnv64,binary_fnv64,gray_fnv64,background,window,k,R\n";
    for (int i = -10; i < 50; ++i) {
        // Rotate the first path each round and reverse the direction every cycle.
        int round = i < 0 ? i + 12 : i;
        for (int j = 0; j < count; ++j) {
            const int id = (round + ((round/count)%2 ? -j : j) + count) % count;
            auto path = paths[stages ? id : 3*id];
            auto* pipeline = path.pipeline;
            const auto start = Clock::now();
            const auto corners = fixed ? fixed : detect_page(input);
            if (!corners) throw std::runtime_error("no page detected");
            const auto detected = fixed ? start : Clock::now();
            const auto gray = rectify(input, *corners, path.warp);
            const auto warped = Clock::now();
            pipeline->run(gray.view());
            const auto end = Clock::now();
            if (gray.width != reference.width || gray.height != reference.height ||
                gray.pixels != reference.pixels || enhanced.pixels != pipeline->enhanced.pixels ||
                binary.pixels != pipeline->binary.pixels) {
                throw std::runtime_error(std::string("geometry output mismatch: ") + path.name);
            }
            if (i < 0) continue;
            std::cout << input.width << ',' << input.height << ',' << input.channels << ','
                      << i + 1 << ',' << j + 1 << ',' << path.name
                      << ',' << gray.width << ',' << gray.height << ','
                      << std::chrono::duration_cast<std::chrono::nanoseconds>(detected-start).count() << ','
                      << std::chrono::duration_cast<std::chrono::nanoseconds>(warped-detected).count() << ','
                      << pipeline->compensate_ns << ',' << pipeline->binary_ns << ','
                      << std::chrono::duration_cast<std::chrono::nanoseconds>(end-start).count() << ','
                      << pipeline->filters.bytes() << ',' << digest(pipeline->enhanced) << ','
                      << digest(pipeline->binary) << ',' << digest(gray) << ",101,31,0.2,128\n";
        }
    }
}

struct Columns {
    ColumnUpdate* update;
    std::vector<std::uint32_t> sums, squares;
    std::int64_t ns = 0;

    void sweep(GrayView page) {
        sums.assign(page.width, 0);
        squares.assign(page.width, 0);
        for (int dy = -15; dy <= 15; ++dy) {
            auto row = page.row(std::min<std::size_t>(std::max(0, dy), page.height - 1));
            for (std::size_t x = 0; x < page.width; ++x) {
                sums[x] += row[x];
                squares[x] += row[x] * row[x];
            }
        }
        const auto start = Clock::now();
        for (std::size_t y = 1; y < page.height; ++y) {
            update(page.row(y > 15 ? y - 16 : 0), page.row(std::min(y + 15, page.height - 1)),
                   sums.data(), squares.data(), page.width);
        }
        ns = std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now() - start).count();
    }
};

void measure_kernel(const GrayImage& page) {
    if (page.height < 2) throw std::invalid_argument("need at least two rows");
    GrayImage enhanced{};
    Filters(Backend::Rolling).compensate(page.view(), enhanced);
    const auto hash = digest(enhanced);
    Columns cpp{update_columns_cpp, {}, {}}, neon{scan_update_columns_u8, {}, {}};
    std::cout << "input_fnv64,width,height,stride,window,round,order,backend,calls,total_ns,checksum\n";
    for (int i = -10; i < 50; ++i) {
        auto& first = i % 2 == 0 ? cpp : neon;
        auto& second = i % 2 == 0 ? neon : cpp;
        first.sweep(enhanced.view());
        second.sweep(enhanced.view());
        if (cpp.sums != neon.sums || cpp.squares != neon.squares) {
            throw std::runtime_error("column sweep mismatch");
        }
        if (i < 0) continue;
        std::uint64_t checksum = 0;
        for (std::size_t x = 0; x < page.width; ++x) {
            checksum = checksum * 31 + cpp.sums[x] + (std::uint64_t(cpp.squares[x]) << 16);
        }
        int order = 0;
        for (auto* path : {&first, &second}) {
            std::cout << hash << ',' << page.width << ',' << page.height << ',' << page.width
                      << ",31," << i + 1 << ',' << ++order << ',' << (path == &cpp ? "rolling" : "neon")
                      << ',' << page.height - 1 << ',' << path->ns << ',' << checksum << '\n';
        }
    }
}
#endif
}  // namespace

int main(int argc, char** argv) {
    try {
        int arg = 1;
        Backend candidate = Backend::Integral;
        const char* name = "integral";
#ifdef SCANLITE_NEON
        const std::string_view mode = argc > 1 ? argv[1] : "";
        if ((mode == "--geometry" || mode == "--stages") && (argc == 3 || argc == 5)) {
            std::optional<Corners> fixed;
            if (argc == 5) {
                if (std::string_view(argv[3]) != "--corners") throw std::invalid_argument("expected --corners");
                Corners q{};
                std::istringstream in(argv[4]);
                for (int j = 0; j < 4; ++j) {
                    if ((j && in.get() != ',') || !(in >> q[j].x) || in.get() != ',' ||
                        !(in >> q[j].y)) throw std::invalid_argument("expected four comma-separated x,y pairs");
                }
                if (in.peek() != EOF) throw std::invalid_argument("extra corner data");
                fixed = q;
            }
            measure_geometry(read_raster(argv[2]), mode == "--stages", fixed);
            std::cout.flush();
            if (!std::cout) throw std::runtime_error("cannot write benchmark CSV");
            return 0;
        }
        if (mode == "--columns" || mode == "--neon" || mode == "--kernel") {
            candidate = mode == "--columns" ? Backend::Columns : Backend::Neon;
            name = argv[arg++] + 2;
        }
#endif
        GrayImage page{};
        if (argc == arg + 1) {
            page = read_page(argv[arg]).gray;
        } else {
            std::cerr << "Usage: scanlite_bench [--kernel|--columns|--neon] input-image\n"
                         "       scanlite_bench (--geometry|--stages) input-image [--corners x0,y0,x1,y1,x2,y2,x3,y3]\n";
            return 2;
        }
#ifdef SCANLITE_NEON
        if (mode == "--kernel") measure_kernel(page);
        else
#endif
            measure(page, candidate, name);
        std::cout.flush();
        if (!std::cout) throw std::runtime_error("cannot write benchmark CSV");
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
