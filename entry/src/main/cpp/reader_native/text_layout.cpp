// 正文段落的原生排版：与 ArkTS @ohos.graphics.text 同一个文字引擎、同一个全局字体集合，
// 输入与 ReaderV2Paginator.buildParagraph 交给 ParagraphBuilder 的完全相同（段落样式 + 逐段样式与文字），
// 只返回分页要用的行信息。在原生后台线程里排，不占 UI 主线程。

#include "text_layout.h"

#include <dlfcn.h>

#include <algorithm>
#include <limits>
#include <memory>
#include <mutex>
#include <string>

#include <native_drawing/drawing_font_collection.h>
#include <native_drawing/drawing_text_typography.h>
#include <native_drawing/drawing_types.h>

namespace reader_native {
namespace {

// 段落行距（API 21）与字体内边距（API 23）的设置函数比应用的最低版本新：运行时查找，
// 直接链接会让整个库在旧系统上加载失败。
using SetAttributeDouble = OH_Drawing_ErrorCode (*)(OH_Drawing_TypographyStyle *, OH_Drawing_TypographyStyleAttributeId,
    double);
using SetAttributeBool = OH_Drawing_ErrorCode (*)(OH_Drawing_TypographyStyle *, OH_Drawing_TypographyStyleAttributeId,
    bool);

struct NewerApis {
    SetAttributeDouble setDouble = nullptr;
    SetAttributeBool setBool = nullptr;
};

const NewerApis &Apis()
{
    static NewerApis apis;
    static std::once_flag once;
    std::call_once(once, []() {
        apis.setDouble = reinterpret_cast<SetAttributeDouble>(
            dlsym(RTLD_DEFAULT, "OH_Drawing_SetTypographyStyleAttributeDouble"));
        apis.setBool = reinterpret_cast<SetAttributeBool>(
            dlsym(RTLD_DEFAULT, "OH_Drawing_SetTypographyStyleAttributeBool"));
    });
    return apis;
}

struct TextStyleDeleter {
    void operator()(OH_Drawing_TextStyle *style) const { OH_Drawing_DestroyTextStyle(style); }
};
struct TypographyStyleDeleter {
    void operator()(OH_Drawing_TypographyStyle *style) const { OH_Drawing_DestroyTypographyStyle(style); }
};
struct HandlerDeleter {
    void operator()(OH_Drawing_TypographyCreate *handler) const { OH_Drawing_DestroyTypographyHandler(handler); }
};
struct TypographyDeleter {
    void operator()(OH_Drawing_Typography *typography) const { OH_Drawing_DestroyTypography(typography); }
};
struct TextBoxDeleter {
    void operator()(OH_Drawing_TextBox *box) const { OH_Drawing_TypographyDestroyTextBox(box); }
};

/** 与 ArkTS lineInk 相同：getRectsForRange(TIGHT, TIGHT) 里有高度的框取最高的上沿和最低的下沿。 */
void InkOf(OH_Drawing_Typography *typography, size_t start, size_t end, double &top, double &bottom)
{
    top = std::numeric_limits<double>::quiet_NaN();
    bottom = std::numeric_limits<double>::quiet_NaN();
    if (end <= start) return;
    std::unique_ptr<OH_Drawing_TextBox, TextBoxDeleter> boxes(OH_Drawing_TypographyGetRectsForRange(typography,
        start, end, RECT_HEIGHT_STYLE_TIGHT, RECT_WIDTH_STYLE_TIGHT));
    if (!boxes) return;
    const size_t count = OH_Drawing_GetSizeOfTextBox(boxes.get());
    double low = std::numeric_limits<double>::max();
    double high = -std::numeric_limits<double>::max();
    for (size_t index = 0; index < count; index++) {
        const double boxTop = OH_Drawing_GetTopFromTextBox(boxes.get(), static_cast<int>(index));
        const double boxBottom = OH_Drawing_GetBottomFromTextBox(boxes.get(), static_cast<int>(index));
        if (boxBottom <= boxTop) continue;
        low = std::min(low, boxTop);
        high = std::max(high, boxBottom);
    }
    if (high <= low) return;
    top = low;
    bottom = high;
}

using TextStylePtr = std::unique_ptr<OH_Drawing_TextStyle, TextStyleDeleter>;

/** 与 ArkTS 把 TextStyle 字段转给文字引擎的方式相同；颜色、阴影、装饰线只影响绘制，这里不设。 */
TextStylePtr MakeTextStyle(const LayoutTextStyle &source)
{
    TextStylePtr style(OH_Drawing_CreateTextStyle());
    if (!style) return style;
    OH_Drawing_SetTextStyleFontSize(style.get(), source.fontSize);
    OH_Drawing_SetTextStyleLetterSpacing(style.get(), source.letterSpacing);
    if (!source.fontFamilies.empty()) {
        std::vector<const char *> families;
        families.reserve(source.fontFamilies.size());
        for (const std::string &family : source.fontFamilies) families.push_back(family.c_str());
        OH_Drawing_SetTextStyleFontFamilies(style.get(), static_cast<int>(families.size()), families.data());
    }
    OH_Drawing_SetTextStyleFontWeight(style.get(), source.fontWeight);
    if (source.wght >= 0) OH_Drawing_TextStyleAddFontVariation(style.get(), "wght", static_cast<float>(source.wght));
    OH_Drawing_SetTextStyleHalfLeading(style.get(), source.halfLeading);
    // ArkTS 的 heightOnly + heightScale 就是这个接口：设字高倍数的同时打开 heightOnly。
    if (source.heightOnly) OH_Drawing_SetTextStyleFontHeight(style.get(), source.heightScale);
    if (!source.locale.empty()) OH_Drawing_SetTextStyleLocale(style.get(), source.locale.c_str());
    if (source.baselineShift != 0) OH_Drawing_TextStyleSetBaselineShift(style.get(), source.baselineShift);
    return style;
}

}  // namespace

std::string TextLayoutUnavailableReason()
{
    const NewerApis &apis = Apis();
    if (!apis.setDouble) return "no OH_Drawing_SetTypographyStyleAttributeDouble (API 21)";
    if (!apis.setBool) return "no OH_Drawing_SetTypographyStyleAttributeBool (API 23)";
    if (!OH_Drawing_GetFontCollectionGlobalInstance()) return "no global font collection";
    return "";
}

extern "C" bool ReaderNativeLayoutParagraphs(
    const std::vector<LayoutTextStyle> &styles, const std::vector<LayoutParagraph> &paragraphs,
    std::vector<double> &out, std::string &error)
{
    std::string reason = TextLayoutUnavailableReason();
    if (!reason.empty()) {
        error = reason;
        return false;
    }
    const NewerApis &apis = Apis();
    OH_Drawing_FontCollection *fonts = OH_Drawing_GetFontCollectionGlobalInstance();
    std::vector<TextStylePtr> textStyles;
    textStyles.reserve(styles.size());
    for (const LayoutTextStyle &style : styles) {
        textStyles.push_back(MakeTextStyle(style));
        if (!textStyles.back()) {
            error = "text style allocation failed";
            return false;
        }
    }
    for (const LayoutParagraph &paragraph : paragraphs) {
        if (paragraph.baseStyle < 0 || static_cast<size_t>(paragraph.baseStyle) >= textStyles.size() ||
            paragraph.runs.size() % 3 != 0) {
            error = "bad paragraph";
            return false;
        }
        std::unique_ptr<OH_Drawing_TypographyStyle, TypographyStyleDeleter> typographyStyle(
            OH_Drawing_CreateTypographyStyle());
        if (!typographyStyle) {
            error = "typography style allocation failed";
            return false;
        }
        OH_Drawing_SetTypographyTextStyle(typographyStyle.get(), textStyles[paragraph.baseStyle].get());
        OH_Drawing_SetTypographyTextAlign(typographyStyle.get(), paragraph.align);
        OH_Drawing_SetTypographyTextDirection(typographyStyle.get(), paragraph.direction);
        OH_Drawing_SetTypographyTextWordBreakType(typographyStyle.get(), paragraph.wordBreak);
        OH_Drawing_SetTypographyTextBreakStrategy(typographyStyle.get(), paragraph.breakStrategy);
        OH_Drawing_SetTypographyTextTrailingSpaceOptimized(typographyStyle.get(), paragraph.trailingSpaceOptimized);
        if (paragraph.lineSpacing >= 0) {
            apis.setDouble(typographyStyle.get(), TYPOGRAPHY_STYLE_ATTR_D_LINE_SPACING, paragraph.lineSpacing);
        }
        if (paragraph.includeFontPadding >= 0) {
            apis.setBool(typographyStyle.get(), TYPOGRAPHY_STYLE_ATTR_B_INCLUDE_FONT_PADDING,
                paragraph.includeFontPadding != 0);
        }
        std::unique_ptr<OH_Drawing_TypographyCreate, HandlerDeleter> handler(
            OH_Drawing_CreateTypographyHandler(typographyStyle.get(), fonts));
        if (!handler) {
            error = "typography handler allocation failed";
            return false;
        }
        const size_t length = paragraph.text.size();
        for (size_t index = 0; index + 2 < paragraph.runs.size(); index += 3) {
            const int32_t start = paragraph.runs[index];
            const int32_t end = paragraph.runs[index + 1];
            const int32_t styleIndex = paragraph.runs[index + 2];
            if (start < 0 || end < start || static_cast<size_t>(end) > length || styleIndex < 0 ||
                static_cast<size_t>(styleIndex) >= textStyles.size()) {
                error = "bad run " + std::to_string(start) + "-" + std::to_string(end) + " style " +
                    std::to_string(styleIndex) + " in text " + std::to_string(length) + " styles " +
                    std::to_string(textStyles.size());
                return false;
            }
            if (end == start) continue;
            OH_Drawing_TypographyHandlerPushTextStyle(handler.get(), textStyles[styleIndex].get());
            OH_Drawing_TypographyHandlerAddEncodedText(handler.get(), paragraph.text.data() + start,
                static_cast<size_t>(end - start) * sizeof(char16_t), TEXT_ENCODING_UTF16);
            OH_Drawing_TypographyHandlerPopTextStyle(handler.get());
        }
        std::unique_ptr<OH_Drawing_Typography, TypographyDeleter> typography(
            OH_Drawing_CreateTypography(handler.get()));
        if (!typography) {
            error = "typography allocation failed";
            return false;
        }
        OH_Drawing_TypographyLayout(typography.get(), paragraph.width);
        const size_t lines = OH_Drawing_TypographyGetLineCount(typography.get());
        out.push_back(static_cast<double>(lines));
        out.push_back(OH_Drawing_TypographyGetHeight(typography.get()));
        out.push_back(OH_Drawing_TypographyGetLongestLine(typography.get()));
        for (size_t line = 0; line < lines; line++) {
            OH_Drawing_LineMetrics metrics {};
            if (!OH_Drawing_TypographyGetLineMetricsAt(typography.get(), static_cast<int>(line), &metrics)) {
                error = "line metrics unavailable";
                return false;
            }
            double inkTop = std::numeric_limits<double>::quiet_NaN();
            double inkBottom = std::numeric_limits<double>::quiet_NaN();
            if (paragraph.wantInk) InkOf(typography.get(), metrics.startIndex, metrics.endIndex, inkTop, inkBottom);
            out.push_back(static_cast<double>(metrics.startIndex));
            out.push_back(static_cast<double>(metrics.endIndex));
            out.push_back(metrics.ascender);
            out.push_back(metrics.descender);
            out.push_back(metrics.height);
            out.push_back(metrics.width);
            out.push_back(metrics.x);
            out.push_back(metrics.y);
            out.push_back(inkTop);
            out.push_back(inkBottom);
        }
    }
    return true;
}

}  // namespace reader_native
