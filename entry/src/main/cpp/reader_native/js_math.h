#ifndef READER_NATIVE_JS_MATH_H
#define READER_NATIVE_JS_MATH_H

#include <cmath>

namespace reader_native {

/**
 * 与 JavaScript Math.round 相同：取最近的整数，恰在中间时取更靠近 +∞ 的那个（-2.5 → -2）。
 * 不用 std::round（中间值远离 0）也不用 floor(x + 0.5)（0.49999999999999994 会进位）；
 * x − floor(x) 在 2^52 以内是精确的。
 */
inline double JsRound(double x)
{
    if (!std::isfinite(x)) return x;
    double r = std::floor(x);
    if (x - r >= 0.5) r += 1.0;
    return r;
}

}  // namespace reader_native

#endif  // READER_NATIVE_JS_MATH_H
