#include <cstdint>
#include <iostream>

extern "C" std::uint32_t scanlite_arm64_probe(std::uint32_t value);

int main() {
    const auto result = scanlite_arm64_probe(21);
    if (result != 42) {
        std::cerr << "arm64 toolchain probe returned " << result << ", expected 42\n";
        return 1;
    }
    return 0;
}
