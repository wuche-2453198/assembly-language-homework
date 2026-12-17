#pragma once

#include "scanlite/scanlite.h"
#include "perspective.h"

#include <filesystem>

namespace scanlite {

enum class Format { Pgm, Png };

struct Page {
    GrayImage gray;
    Format output_format;
};

Raster read_raster(const std::filesystem::path& path);
Page read_page(const std::filesystem::path& path);
void write_page(const std::filesystem::path& path, GrayView image, Format format);

}  // namespace scanlite
