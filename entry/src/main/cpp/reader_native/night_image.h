#ifndef READER_NATIVE_NIGHT_IMAGE_H
#define READER_NATIVE_NIGHT_IMAGE_H

#include <cstddef>
#include <cstdint>

namespace reader_native {

/** 与 ReaderNightImage 的取值对应：1 调暗、2 反色、3 自动（按取样判断反色还是调暗）。 */
enum class NightImageMode : int {
    kDim = 1,
    kInvert = 2,
    kAuto = 3,
};

/**
 * 就地处理 readPixels 读出的紧凑 BGRA_8888 像素，结果与 ReaderNightImageCache 的 ArkTS 实现逐字节相同
 * （同样的运算顺序与取整规则，编译时关掉乘加融合）。返回是否做了反色。
 */
bool ProcessNightImage(uint8_t *bgra, size_t length, NightImageMode mode);

/** 自动模式的判断：每 7 个像素取一个，透明处按白色书页合成；同 ReaderNightImage.shouldInvert。 */
bool NightImageShouldInvert(const uint8_t *bgra, size_t length);

}  // namespace reader_native

#endif  // READER_NATIVE_NIGHT_IMAGE_H
