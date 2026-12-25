#ifndef READER_NATIVE_TEXT_LAYOUT_H
#define READER_NATIVE_TEXT_LAYOUT_H

#include <cstdint>
#include <string>
#include <vector>

namespace reader_native {

/** 一种文字样式，字段与 ArkTS graphicsText.TextStyle 里影响断行和行高的那几项一一对应。 */
struct LayoutTextStyle {
    double fontSize = 14;
    double letterSpacing = 0;
    std::vector<std::string> fontFamilies;
    int32_t fontWeight = 3;       // graphicsText.FontWeight，与 OH_Drawing_FontWeight 取值相同
    double wght = -1;             // 'wght' 可变轴，<0 表示不设
    bool halfLeading = false;
    bool heightOnly = false;
    double heightScale = 1;
    std::string locale;
    double baselineShift = 0;
};

/** 一个段落：与 ArkTS 的 ParagraphStyle + 逐段 pushStyle/addText 相同的输入。 */
struct LayoutParagraph {
    std::u16string text;
    double width = 0;
    int32_t align = 0;            // graphicsText.TextAlign，与 OH_Drawing_TextAlign 取值相同
    int32_t direction = 1;        // graphicsText.TextDirection
    int32_t wordBreak = 2;        // graphicsText.WordBreak
    int32_t breakStrategy = 0;    // graphicsText.BreakStrategy
    bool trailingSpaceOptimized = false;
    double lineSpacing = -1;      // <0 表示不设（ArkTS 字段未给）
    int32_t includeFontPadding = -1;  // -1 不设，0/1
    int32_t baseStyle = 0;        // 段落默认样式在样式表里的下标
    bool wantInk = false;         // 要不要每行的字形墨迹上下沿（getRectsForRange TIGHT/TIGHT 的并集）
    std::vector<int32_t> runs;    // [起, 止, 样式下标] × n，下标是 text 里的 UTF-16 位置
};

/**
 * 每段排出的结果依次写进 out：[行数, 段落高, 最长行宽, 每行 kLineFields 个数 …]。
 * 每行：起, 止, ascender, descender, 行高, 行宽, x, y（行顶）——与 ArkTS LineMetrics 的 startIndex、endIndex、
 * ascent、descent、height、width、left、topHeight 相同；最后是墨迹上沿、下沿（没要或这一行没有墨迹时为 NaN）。
 */
constexpr int kLineFields = 10;

/** 系统接口齐全（段落行距与字体内边距的设置函数在这台设备上存在）时返回空串，否则返回缺少的原因。 */
std::string TextLayoutUnavailableReason();

/**
 * 在当前线程排版；样式或段落参数不合法时返回 false 并写 error。
 * 库里的符号默认都隐藏，这个函数名特意留着，在这里面崩溃时系统给的调用栈才认得出是原生排版（见 NativeCrashFrames）。
 * 要用 extern "C" 的短名字：系统只记 255 个字符以内的函数名，带着这几个参数类型的 C++ 名字超长，记下来是空的。
 */
extern "C" __attribute__((visibility("default"))) bool ReaderNativeLayoutParagraphs(
    const std::vector<LayoutTextStyle> &styles, const std::vector<LayoutParagraph> &paragraphs,
    std::vector<double> &out, std::string &error);

}  // namespace reader_native

#endif  // READER_NATIVE_TEXT_LAYOUT_H
