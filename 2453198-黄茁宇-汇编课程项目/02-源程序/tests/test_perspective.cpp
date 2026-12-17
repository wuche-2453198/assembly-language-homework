#include "perspective.h"

#include <algorithm>
#include <cmath>
#include <iostream>
#include <limits>
#include <stdexcept>

using namespace scanlite;

static void check(bool ok, const char* what) {
    if (!ok) throw std::runtime_error(what);
}

static double distance(Point p, Point q) { return std::hypot(p.x - q.x, p.y - q.y); }

// Fixed camera model, independent of the production four-point solver.
static Point camera(double u, double v) {
    return {(750*u + 100*v + 160) / (1 + 0.25*u), (50*u + 600*v + 120) / (1 + 0.25*u)};
}

static void grid() {
    const Corners truth{camera(0,0), camera(1,0), camera(1,1), camera(0,1)};
    Raster photo{960, 800, 1, {}};
    for (int y = 0; y < 800; ++y) {
        for (int x = 0; x < 960; ++x) {
            // Solve the camera's two linear equations for (u,v) at each source pixel.
            double a = 750 - 0.25*x, b = 50 - 0.25*y;
            double u = ((x-160)*600 - (y-120)*100) / (a*600 - b*100);
            double v = (a*(y-120) - b*(x-160)) / (a*600 - b*100);
            bool paper = u >= 0 && u <= 1 && v >= 0 && v <= 1;
            bool line = std::min(std::abs(std::remainder(10*u, 1.0)), std::abs(std::remainder(10*v, 1.0))) < 0.04;
            bool inside = u > .05 && u < .95 && v > .05 && v < .95;
            photo.pixels.push_back(!paper ? 55 : line && inside ? 20 : 230);
        }
    }
    auto detected = detect_page(photo);
    check(detected.has_value(), "no grid detected");
    double corner = 0, exact = 0, automatic = 0;
    for (int i = 0; i < 4; ++i) corner = std::max(corner, distance((*detected)[i], truth[i]));
    auto manual = projection(960, 800, truth), found = projection(960, 800, *detected);
    auto rect = rectify(photo, truth);
    for (int y = 0; y <= 10; ++y) {
        for (int x = 0; x <= 10; ++x) {
            double u = x / 10.0, v = y / 10.0;
            exact = std::max(exact, distance(camera(u,v), manual.map(u,v)));
            automatic = std::max(automatic, distance(camera(u,v), found.map(u,v)));
            if (x && y && x < 10 && y < 10) {
                auto pixel = rect.view().row(std::lround(v*(rect.height-1)))[std::lround(u*(rect.width-1))];
                check(pixel < 60, "misaligned grid intersection");
            }
        }
    }
    std::cout << "max_corner_px=" << corner << " max_grid_px=" << automatic
              << " known_grid_px=" << exact << '\n';
    check(corner < 4 && automatic < 5 && exact < 1e-9, "geometry regression");
}

static void boundaries() {
    Raster r{5, 4, 1, {}};
    for (int i = 0; i < 20; ++i) r.pixels.push_back(i * 10);
    Corners all{{{0,0},{4,0},{4,3},{0,3}}};
    check(rectify(r, all).pixels == r.pixels, "identity mismatch");
    Corners sub{{{0.5,0.5},{3.5,0.5},{3.5,2.5},{0.5,2.5}}};
    auto crop = rectify(r, sub);
    check(crop.width == 4 && crop.height == 3 && crop.pixels[0] == 30 && crop.pixels.back() == 160,
          "bilinear or extent mismatch");
    Raster color{3, 2, 4, {}};
    for (int i = 0; i < 6; ++i) {
        color.pixels.insert(color.pixels.end(), {static_cast<unsigned char>(i % 3 == 1 ? 255 : 0),0,0,255});
    }
    check(rectify(color, {{{0.5,0},{1.5,0},{1.5,1},{0.5,1}}}).pixels[0] == 39, "RGB sampling");
    for (auto bad : {Point{-1,0}, Point{5,2}, Point{4,0}, Point{3,2}, Point{3.9999,0.001},
                     Point{std::numeric_limits<double>::quiet_NaN(),1}}) {
        auto q = all;
        q[0] = bad;
        try { rectify(r, q); throw std::runtime_error("invalid corner accepted"); }
        catch (const std::invalid_argument&) {}
    }
    std::swap(all[1], all[2]);
    try { rectify(r, all); throw std::runtime_error("crossing corners accepted"); }
    catch (const std::invalid_argument&) {}
    check(!detect_page(r), "tiny image detected");
    check(!detect_page({320,240,1,std::vector<std::uint8_t>(320*240,255)}), "blank image detected");
    try { detect_page({0,0,1,{}}); throw std::runtime_error("empty input accepted"); }
    catch (const std::invalid_argument&) {}
}

int main() {
    try { grid(); boundaries(); }
    catch (const std::exception& e) { std::cerr << e.what() << '\n'; return 1; }
}
