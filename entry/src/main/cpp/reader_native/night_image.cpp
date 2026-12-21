#include "night_image.h"

#include <algorithm>
#include <cmath>

#include "js_math.h"

namespace reader_native {
namespace {

// 与 ReaderNightImage / ReaderNightImageCache 的常量一致。
constexpr double kDimBrightness = 0.8;
constexpr double kInvertAmount = 0.92;
constexpr double kAutoMinLuma = 0.72;
constexpr double kAutoMaxColorful = 0.12;
constexpr double kAutoColorSpread = 0.18;
constexpr size_t kSampleStride = 7;

void DimBgra(uint8_t *bgra, size_t length)
{
    const double k = kDimBrightness;
    for (size_t i = 0; i + 3 < length; i += 4) {
        bgra[i] = static_cast<uint8_t>(JsRound(bgra[i] * k));
        bgra[i + 1] = static_cast<uint8_t>(JsRound(bgra[i + 1] * k));
        bgra[i + 2] = static_cast<uint8_t>(JsRound(bgra[i + 2] * k));
    }
}

uint8_t ClampByte(double value)
{
    // Math.max(0, Math.min(255, Math.round(value)))
    const double rounded = JsRound(value);
    return static_cast<uint8_t>(std::max(0.0, std::min(255.0, rounded)));
}

void InvertBgra(uint8_t *bgra, size_t length)
{
    const double a = kInvertAmount;
    const double offset = a * 255;
    for (size_t i = 0; i + 3 < length; i += 4) {
        const double alpha = bgra[i + 3];
        if (alpha == 0) continue;
        const double b = bgra[i];
        const double g = bgra[i + 1];
        const double r = bgra[i + 2];
        const double shift = offset * alpha / 255 - 2 * a * (0.2126 * r + 0.7152 * g + 0.0722 * b);
        bgra[i] = ClampByte(b + shift);
        bgra[i + 1] = ClampByte(g + shift);
        bgra[i + 2] = ClampByte(r + shift);
    }
}

}  // namespace

bool NightImageShouldInvert(const uint8_t *bgra, size_t length)
{
    const size_t pixelCount = length / 4;
    size_t counted = 0;
    double lumaSum = 0;
    size_t colorful = 0;
    for (size_t pixel = 0; pixel < pixelCount; pixel += kSampleStride) {
        const size_t i = pixel * 4;
        // 采样按 RGBA 读：R 在 BGRA 的第 2 个字节。
        const double alpha = bgra[i + 3] / 255.0;
        const double r = (bgra[i + 2] * alpha + 255 * (1 - alpha)) / 255;
        const double g = (bgra[i + 1] * alpha + 255 * (1 - alpha)) / 255;
        const double b = (bgra[i] * alpha + 255 * (1 - alpha)) / 255;
        lumaSum += 0.2126 * r + 0.7152 * g + 0.0722 * b;
        if (std::max(std::max(r, g), b) - std::min(std::min(r, g), b) > kAutoColorSpread) colorful++;
        counted++;
    }
    if (counted == 0) return true;
    const double count = static_cast<double>(counted);
    return lumaSum / count >= kAutoMinLuma && static_cast<double>(colorful) / count <= kAutoMaxColorful;
}

bool ProcessNightImage(uint8_t *bgra, size_t length, NightImageMode mode)
{
    bool invert = mode == NightImageMode::kInvert;
    if (mode == NightImageMode::kAuto) invert = NightImageShouldInvert(bgra, length);
    if (invert) {
        InvertBgra(bgra, length);
    } else {
        DimBgra(bgra, length);
    }
    return invert;
}

}  // namespace reader_native
