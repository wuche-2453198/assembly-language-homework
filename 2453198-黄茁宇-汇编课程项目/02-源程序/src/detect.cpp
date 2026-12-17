#include "perspective.h"

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <vector>

namespace scanlite {
namespace {

double cross(Point a, Point b, Point c) {
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
}

int brightness(const Raster& source, int x, int y) {
    const auto* p = source.at(x, y);
    return source.channels == 1 ? p[0] : std::min({p[0], p[1], p[2]});
}

// Fit four lines in original pixels. A low-resolution hull can lose a long
// sliver near a corner even when most of each edge was detected correctly.
Corners refine(const Raster& source, const Corners& rough) {
    struct Line { double a, b, c; }; // a*x + b*y = c
    Line lines[4];
    for (int i = 0; i < 4; ++i) {
        auto p = rough[i], q = rough[(i+1)%4];
        double dx = q.x - p.x, dy = q.y - p.y;
        double length = std::hypot(dx, dy);
        double nx = -dy / length, ny = dx / length;
        int radius = int(std::clamp(length * .035, 4., 80.));
        std::vector<Point> offsets;
        for (int j = 0; j < 64; ++j) {
            double t = (j + 4.) / 71.;
            auto light = [&](int k) {
                auto x = std::lround(p.x + t * dx + k * nx);
                auto y = std::lround(p.y + t * dy + k * ny);
                if (x < 0 || y < 0 || std::size_t(x) >= source.width || std::size_t(y) >= source.height) return -1;
                return brightness(source, x, y);
            };
            int best = 0, at = 0;
            for (int k = -radius; k <= radius; ++k) {
                int outer = light(k-1), inner = light(k+1);
                if (outer >= 0 && inner - outer > best) { best = inner - outer; at = k; }
            }
            if (best >= 12) offsets.push_back({t, at + 0.5});
        }
        // Refit normal displacement after excluding isolated gradients from text.
        double slope = 0, intercept = 0;
        for (int pass = 0; pass < 2; ++pass) {
            double n = 0, x = 0, y = 0, xx = 0, xy = 0;
            for (auto s : offsets) {
                if (pass && std::abs(s.y - slope*s.x - intercept) > std::max(2., radius*.25)) continue;
                n++; x += s.x; y += s.y; xx += s.x*s.x; xy += s.x*s.y;
            }
            if (n < 32) return rough;
            slope = (n*xy - x*y) / (n*xx - x*x);
            intercept = (y - slope*x) / n;
        }
        double a = nx - slope * dx / (length*length);
        double b = ny - slope * dy / (length*length);
        lines[i] = {a, b, a*p.x + b*p.y + intercept};
    }
    Corners fitted{};
    for (int i = 0; i < 4; ++i) {
        auto p = lines[(i+3)%4], q = lines[i];
        double det = p.a*q.b - p.b*q.a;
        if (std::abs(det) < 0.05) return rough;
        fitted[i] = {(p.c*q.b - p.b*q.c) / det, (p.a*q.c - p.c*q.a) / det};
        if (std::hypot(fitted[i].x - rough[i].x, fitted[i].y - rough[i].y) >
            .05 * std::min(source.width, source.height)) return rough;
    }
    try { projection(source.width, source.height, fitted); }
    catch (const std::invalid_argument&) { return rough; }
    return fitted;
}

// Only the left and right extremes of each occupied row can be hull vertices.
std::optional<Corners> outline(const std::vector<int>& component, int w, int h) {
    std::vector<int> left(h, w), right(h, -1);
    for (int i : component) {
        left[i / w] = std::min(left[i / w], i % w);
        right[i / w] = std::max(right[i / w], i % w);
    }
    std::vector<Point> hull;
    auto append = [&](Point p, std::size_t base) {
        while (hull.size() >= base + 2 && cross(hull[hull.size()-2], hull.back(), p) <= 0) {
            hull.pop_back();
        }
        hull.push_back(p);
    };
    // Sort by y then x, walk the two chains in opposite directions.
    std::vector<Point> points;
    for (int y = 0; y < h; ++y) {
        if (right[y] < 0) continue;
        points.push_back({double(left[y]), double(y)});
        if (right[y] != left[y]) points.push_back({double(right[y]), double(y)});
    }
    if (points.size() < 4) return {};
    for (auto p : points) append(p, 0);
    auto base = hull.size() - 1;
    for (auto i = points.size() - 1; i > 0; --i) append(points[i-1], base);
    hull.pop_back();
    if (hull.size() < 4) return {};
    // Discard the least significant vertex (smallest lost triangle) each time.
    while (hull.size() > 4) {
        std::size_t n = hull.size(), remove = 0;
        double smallest = 1e20;
        for (std::size_t i = 0; i < n; ++i) {
            double area = cross(hull[(i+n-1)%n], hull[i], hull[(i+1)%n]);
            if (area < smallest) { smallest = area; remove = i; }
        }
        hull.erase(hull.begin() + remove);
    }
    auto first = std::min_element(hull.begin(), hull.end(), [](Point a, Point b) {
        return a.x + a.y < b.x + b.y;
    });
    std::rotate(hull.begin(), first, hull.end());
    return Corners{hull[0], hull[1], hull[2], hull[3]};
}

// Require independent evidence along all four sides. This excludes the whole
// frame, partial pages and bright patches with a roughly rectangular hull.
double score(const Corners& q, const std::vector<int>& light, int w, int h) {
    double area = (cross(q[0], q[1], q[2]) + cross(q[0], q[2], q[3])) / (2 * w * h);
    if (area < 0.10) return 0;
    auto sample = [&](double x, double y) {
        int i = int(std::round(x)), j = int(std::round(y));
        return i < 0 || j < 0 || i >= w || j >= h ? -1 : light[j*w+i];
    };
    int total = 0;
    for (int i = 0; i < 4; ++i) {
        auto a = q[i], b = q[(i+1)%4];
        double dx = b.x - a.x, dy = b.y - a.y;
        double length = std::hypot(dx, dy);
        if (length < 0.12 * std::min(w, h)) return 0;
        // Leave room for page curl and slightly rounded corners in the hull.
        double offset = std::clamp(0.03 * length, 3.0, 14.0);
        double nx = -dy * offset / length, ny = dx * offset / length;
        int votes = 0;
        for (int j = 1; j <= 32; ++j) {
            double x = a.x + dx * j / 33, y = a.y + dy * j / 33;
            int outside = sample(x - nx, y - ny);
            if (outside >= 0 && sample(x + nx, y + ny) - outside >= 12) ++votes;
        }
        if (votes < 15) return 0;
        total += votes;
    }
    return area * total;
}
}  // namespace

std::optional<Corners> detect_page(const Raster& source) {
    source.validate();
    if (std::min(source.width, source.height) < 32) return {};
    const auto step = (std::max(source.width, source.height) + 767) / 768;
    const int w = int((source.width - 1) / step + 1);
    const int h = int((source.height - 1) / step + 1);
    std::vector<int> light(w * h);
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            // Favor light neutral paper over saturated desktops.
            light[y*w+x] = brightness(source, x * step, y * step);
        }
    }
    auto [lo, hi] = std::minmax_element(light.begin(), light.end());
    if (*hi - *lo < 12) return {};
    double best = 0;
    std::optional<Corners> result;
    std::vector<int> queue;
    std::vector<unsigned char> available(w * h);
    for (int level : {2, 3, 4, 5, 6, 7}) {
        const int threshold = *lo + (*hi - *lo) * level / 8;
        for (int i = 0; i < w*h; ++i) available[i] = light[i] >= threshold;
        for (int seed = 0; seed < w*h; ++seed) {
            if (!available[seed]) continue;
            queue.clear();
            auto visit = [&](int i) {
                if (available[i]) { available[i] = 0; queue.push_back(i); }
            };
            visit(seed);
            for (std::size_t j = 0; j < queue.size(); ++j) {
                int i = queue[j];
                if (i % w) visit(i - 1);
                if (i % w + 1 < w) visit(i + 1);
                if (i >= w) visit(i - w);
                if (i + w < w*h) visit(i + w);
            }
            if (queue.size() < std::size_t(w*h/16)) continue;
            auto q = outline(queue, w, h);
            if (!q) continue;
            const double confidence = score(*q, light, w, h);
            if (confidence <= best) continue;
            for (auto& p : *q) { p.x *= step; p.y *= step; }
            try { projection(source.width, source.height, *q); }
            catch (const std::invalid_argument&) { continue; }
            best = confidence;
            result = q;
        }
    }
    if (result) *result = refine(source, *result);
    return result;
}

}  // namespace scanlite
