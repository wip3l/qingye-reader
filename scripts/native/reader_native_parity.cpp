// reader-native-parity-check.mjs 用的命令行驱动：把阅读器原生计算的纯 C++ 部分（不含 NAPI）编进来，
// 读 Node 写的输入文件、写结果，交给脚本与 ArkTS 实现逐字节比对。
//
//   night <mode> <in.bin> <out.bin>          就地处理 BGRA，标准输出打印 1（反色）或 0
//   t2s <chars.u16> <phrases.u16> <in> <out> 逐段繁→简；输入输出格式：u32 段数，每段 u32 码元数 + UTF-16LE

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>

#include "night_image.h"
#include "t2s_dictionary.h"

namespace {

std::vector<uint8_t> ReadFile(const char *path)
{
    std::ifstream in(path, std::ios::binary);
    return std::vector<uint8_t>(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
}

void WriteFile(const char *path, const std::vector<uint8_t> &bytes)
{
    std::ofstream out(path, std::ios::binary);
    out.write(reinterpret_cast<const char *>(bytes.data()), static_cast<std::streamsize>(bytes.size()));
}

std::u16string ToU16(const std::vector<uint8_t> &bytes, size_t offset, size_t units)
{
    std::u16string text(units, u'\0');
    for (size_t i = 0; i < units; i++) {
        text[i] = static_cast<char16_t>(bytes[offset + i * 2] | (bytes[offset + i * 2 + 1] << 8));
    }
    return text;
}

uint32_t ReadU32(const std::vector<uint8_t> &bytes, size_t offset)
{
    return static_cast<uint32_t>(bytes[offset]) | (static_cast<uint32_t>(bytes[offset + 1]) << 8) |
        (static_cast<uint32_t>(bytes[offset + 2]) << 16) | (static_cast<uint32_t>(bytes[offset + 3]) << 24);
}

void PushU32(std::vector<uint8_t> &out, uint32_t value)
{
    for (int shift = 0; shift < 32; shift += 8) out.push_back(static_cast<uint8_t>(value >> shift));
}

}  // namespace

int main(int argc, char **argv)
{
    if (argc == 5 && std::strcmp(argv[1], "night") == 0) {
        std::vector<uint8_t> pixels = ReadFile(argv[3]);
        const bool inverted = reader_native::ProcessNightImage(pixels.data(), pixels.size(),
            static_cast<reader_native::NightImageMode>(std::atoi(argv[2])));
        WriteFile(argv[4], pixels);
        std::printf("%d\n", inverted ? 1 : 0);
        return 0;
    }
    if (argc == 6 && std::strcmp(argv[1], "t2s") == 0) {
        const std::vector<uint8_t> chars = ReadFile(argv[2]);
        const std::vector<uint8_t> phrases = ReadFile(argv[3]);
        std::string error;
        auto dictionary = reader_native::T2sDictionary::Build(ToU16(chars, 0, chars.size() / 2),
            ToU16(phrases, 0, phrases.size() / 2), error);
        if (!dictionary) {
            std::fprintf(stderr, "build failed: %s\n", error.c_str());
            return 2;
        }
        const std::vector<uint8_t> input = ReadFile(argv[4]);
        std::vector<uint8_t> output;
        const uint32_t count = ReadU32(input, 0);
        PushU32(output, count);
        size_t offset = 4;
        for (uint32_t index = 0; index < count; index++) {
            const uint32_t units = ReadU32(input, offset);
            offset += 4;
            const std::u16string converted = dictionary->Convert(ToU16(input, offset, units), true);
            offset += units * 2;
            PushU32(output, static_cast<uint32_t>(converted.size()));
            for (char16_t unit : converted) {
                output.push_back(static_cast<uint8_t>(unit & 0xFF));
                output.push_back(static_cast<uint8_t>(unit >> 8));
            }
        }
        WriteFile(argv[5], output);
        std::printf("%zu %zu\n", dictionary->Size(), dictionary->MaxLength());
        return 0;
    }
    std::fprintf(stderr, "usage: night <mode> <in> <out> | t2s <chars> <phrases> <in> <out>\n");
    return 1;
}
