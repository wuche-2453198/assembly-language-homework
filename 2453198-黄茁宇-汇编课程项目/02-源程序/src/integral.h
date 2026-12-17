#pragma once

#include "scanlite/scanlite.h"

namespace scanlite {

struct Moments {
    std::uint64_t sum;
    std::uint64_t squares;
};

// The padded prefix tables include a zero row and column. A window centered
// at (x, y) in the original image begins at (x, y) in the padded image.
class Integral {
public:
    void reset(GrayView source, int window, bool with_squares);
    Moments at(std::size_t x, std::size_t y) const;
    std::size_t bytes() const { return table_.capacity() * sizeof(std::uint64_t); }

private:
    std::size_t side_;
    std::size_t pitch_;
    std::size_t square_offset_;
    std::vector<std::uint64_t> table_;
};

}  // namespace scanlite
