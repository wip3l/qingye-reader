// 阅读器的原生计算：夜间插图的调暗/反色、繁→简转换、正文段落排版。都在原生后台线程算，不占 UI 主线程；
// 结果与对应的 ArkTS 实现逐字节/逐字一致（见 scripts/reader-native-parity-check.mjs 的比对）。

#include <cstring>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <vector>

#include "napi/native_api.h"
#include "napi_util.h"
#include "night_image.h"
#include "ripple_turn.h"
#include "t2s_dictionary.h"
#include "text_layout.h"

namespace reader_native {
namespace {

// ---- 夜间插图 ----

class NightImageJob : public AsyncJobBase {
public:
    uint8_t *pixels = nullptr;
    size_t length = 0;
    NightImageMode mode = NightImageMode::kDim;
    bool inverted = false;

    void Execute() override { inverted = ProcessNightImage(pixels, length, mode); }

    napi_value Resolve(napi_env env) override
    {
        napi_value result = nullptr;
        napi_get_boolean(env, inverted, &result);
        return result;
    }
};

/** nightImageProcess(pixels: ArrayBuffer, mode: number): Promise<boolean>，就地改写 BGRA 像素，返回是否反色。 */
napi_value NightImageProcess(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return ThrowError(env, "nightImageProcess(pixels, mode)");
    }
    bool isArrayBuffer = false;
    void *data = nullptr;
    size_t length = 0;
    if (napi_is_arraybuffer(env, args[0], &isArrayBuffer) != napi_ok || !isArrayBuffer ||
        napi_get_arraybuffer_info(env, args[0], &data, &length) != napi_ok) {
        return ThrowError(env, "nightImageProcess: pixels must be an ArrayBuffer");
    }
    int32_t mode = 0;
    if (napi_get_value_int32(env, args[1], &mode) != napi_ok || mode < 1 || mode > 3) {
        return ThrowError(env, "nightImageProcess: mode must be 1, 2 or 3");
    }
    auto job = std::make_unique<NightImageJob>();
    job->pixels = static_cast<uint8_t *>(data);
    job->length = data ? length : 0;
    job->mode = static_cast<NightImageMode>(mode);
    // 后台线程直接改这块内存，做完之前留住它。
    if (!job->Hold(env, args[0])) return ThrowError(env, "nightImageProcess: cannot hold pixels");
    return QueueJob(env, "reader_native_night_image", std::move(job));
}

// ---- 繁→简 ----

std::mutex g_dictionaryMutex;
std::vector<std::shared_ptr<const T2sDictionary>> g_dictionaries;

std::shared_ptr<const T2sDictionary> DictionaryAt(napi_env env, napi_value value)
{
    int32_t handle = 0;
    if (napi_get_value_int32(env, value, &handle) != napi_ok || handle <= 0) return nullptr;
    std::lock_guard<std::mutex> lock(g_dictionaryMutex);
    if (static_cast<size_t>(handle) > g_dictionaries.size()) return nullptr;
    return g_dictionaries[static_cast<size_t>(handle) - 1];
}

/** t2sCreate(characters: string, phrases: string): number，字典不完整时抛错。 */
napi_value T2sCreate(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return ThrowError(env, "t2sCreate(characters, phrases)");
    }
    std::u16string characters;
    std::u16string phrases;
    if (!ReadUtf16(env, args[0], characters) || !ReadUtf16(env, args[1], phrases)) {
        return ThrowError(env, "t2sCreate: arguments must be strings");
    }
    std::string error;
    std::unique_ptr<T2sDictionary> dictionary;
    try {
        dictionary = T2sDictionary::Build(characters, phrases, error);
    } catch (const std::exception &caught) {
        error = caught.what();
    }
    if (!dictionary) return ThrowError(env, error.empty() ? "t2sCreate failed" : error.c_str());
    int32_t handle = 0;
    {
        std::lock_guard<std::mutex> lock(g_dictionaryMutex);
        g_dictionaries.push_back(std::shared_ptr<const T2sDictionary>(dictionary.release()));
        handle = static_cast<int32_t>(g_dictionaries.size());
    }
    napi_value result = nullptr;
    napi_create_int32(env, handle, &result);
    return result;
}

/** t2sConvert(handle: number, text: string): string，同步，给标题、查找摘录这类短文本用。 */
napi_value T2sConvert(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return ThrowError(env, "t2sConvert(handle, text)");
    }
    std::shared_ptr<const T2sDictionary> dictionary = DictionaryAt(env, args[0]);
    if (!dictionary) return ThrowError(env, "t2sConvert: invalid dictionary");
    std::u16string text;
    if (!ReadUtf16(env, args[1], text)) return ThrowError(env, "t2sConvert: text must be a string");
    try {
        return MakeUtf16(env, dictionary->Convert(text, true));
    } catch (const std::exception &caught) {
        return ThrowError(env, caught.what());
    }
}

class T2sPartsJob : public AsyncJobBase {
public:
    std::shared_ptr<const T2sDictionary> dictionary;
    std::vector<std::u16string> parts;

    void Execute() override
    {
        for (std::u16string &part : parts) part = dictionary->Convert(part, true);
    }

    napi_value Resolve(napi_env env) override
    {
        napi_value array = nullptr;
        if (napi_create_array_with_length(env, parts.size(), &array) != napi_ok) return nullptr;
        for (size_t index = 0; index < parts.size(); index++) {
            napi_set_element(env, array, static_cast<uint32_t>(index), MakeUtf16(env, parts[index]));
        }
        return array;
    }
};

/**
 * t2sConvertParts(handle: number, parts: string[]): Promise<string[]>：每段单独转换（段与段之间不连词），
 * 与 ArkTS 按片段逐段调用 convertSameLength 的结果相同。
 */
napi_value T2sConvertParts(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return ThrowError(env, "t2sConvertParts(handle, parts)");
    }
    auto job = std::make_unique<T2sPartsJob>();
    job->dictionary = DictionaryAt(env, args[0]);
    if (!job->dictionary) return ThrowError(env, "t2sConvertParts: invalid dictionary");
    bool isArray = false;
    uint32_t count = 0;
    if (napi_is_array(env, args[1], &isArray) != napi_ok || !isArray ||
        napi_get_array_length(env, args[1], &count) != napi_ok) {
        return ThrowError(env, "t2sConvertParts: parts must be an array");
    }
    job->parts.resize(count);
    for (uint32_t index = 0; index < count; index++) {
        napi_value element = nullptr;
        if (napi_get_element(env, args[1], index, &element) != napi_ok ||
            !ReadUtf16(env, element, job->parts[index])) {
            return ThrowError(env, "t2sConvertParts: parts must be strings");
        }
    }
    return QueueJob(env, "reader_native_t2s", std::move(job));
}

// ---- 正文段落排版 ----

bool GetProperty(napi_env env, napi_value object, const char *name, napi_value &value)
{
    bool has = false;
    if (napi_has_named_property(env, object, name, &has) != napi_ok || !has) return false;
    if (napi_get_named_property(env, object, name, &value) != napi_ok) return false;
    napi_valuetype type = napi_undefined;
    return napi_typeof(env, value, &type) == napi_ok && type != napi_undefined && type != napi_null;
}

double GetDouble(napi_env env, napi_value object, const char *name, double fallback)
{
    napi_value value = nullptr;
    double result = fallback;
    if (!GetProperty(env, object, name, value) || napi_get_value_double(env, value, &result) != napi_ok) {
        return fallback;
    }
    return result;
}

int32_t GetInt(napi_env env, napi_value object, const char *name, int32_t fallback)
{
    napi_value value = nullptr;
    int32_t result = fallback;
    if (!GetProperty(env, object, name, value) || napi_get_value_int32(env, value, &result) != napi_ok) {
        return fallback;
    }
    return result;
}

bool GetBool(napi_env env, napi_value object, const char *name, bool fallback)
{
    napi_value value = nullptr;
    bool result = fallback;
    if (!GetProperty(env, object, name, value) || napi_get_value_bool(env, value, &result) != napi_ok) {
        return fallback;
    }
    return result;
}

bool ReadUtf8(napi_env env, napi_value value, std::string &out)
{
    size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) return false;
    std::string text(length + 1, '\0');
    if (napi_get_value_string_utf8(env, value, &text[0], text.size(), &length) != napi_ok) return false;
    text.resize(length);
    out = std::move(text);
    return true;
}

bool ReadStyle(napi_env env, napi_value object, LayoutTextStyle &style)
{
    style.fontSize = GetDouble(env, object, "fontSize", style.fontSize);
    style.letterSpacing = GetDouble(env, object, "letterSpacing", style.letterSpacing);
    style.fontWeight = GetInt(env, object, "fontWeight", style.fontWeight);
    style.wght = GetDouble(env, object, "wght", style.wght);
    style.halfLeading = GetBool(env, object, "halfLeading", style.halfLeading);
    style.heightOnly = GetBool(env, object, "heightOnly", style.heightOnly);
    style.heightScale = GetDouble(env, object, "heightScale", style.heightScale);
    style.baselineShift = GetDouble(env, object, "baselineShift", style.baselineShift);
    napi_value value = nullptr;
    if (GetProperty(env, object, "locale", value) && !ReadUtf8(env, value, style.locale)) return false;
    if (GetProperty(env, object, "fontFamilies", value)) {
        uint32_t count = 0;
        if (napi_get_array_length(env, value, &count) != napi_ok) return false;
        for (uint32_t index = 0; index < count; index++) {
            napi_value element = nullptr;
            std::string family;
            if (napi_get_element(env, value, index, &element) != napi_ok || !ReadUtf8(env, element, family)) {
                return false;
            }
            style.fontFamilies.push_back(std::move(family));
        }
    }
    return true;
}

bool ReadParagraph(napi_env env, napi_value object, LayoutParagraph &paragraph)
{
    napi_value value = nullptr;
    if (!GetProperty(env, object, "text", value) || !ReadUtf16(env, value, paragraph.text)) return false;
    paragraph.width = GetDouble(env, object, "width", paragraph.width);
    paragraph.align = GetInt(env, object, "align", paragraph.align);
    paragraph.direction = GetInt(env, object, "direction", paragraph.direction);
    paragraph.wordBreak = GetInt(env, object, "wordBreak", paragraph.wordBreak);
    paragraph.breakStrategy = GetInt(env, object, "breakStrategy", paragraph.breakStrategy);
    paragraph.trailingSpaceOptimized = GetBool(env, object, "trailingSpaceOptimized", false);
    paragraph.lineSpacing = GetDouble(env, object, "lineSpacing", -1);
    paragraph.includeFontPadding = GetInt(env, object, "includeFontPadding", -1);
    paragraph.wantInk = GetBool(env, object, "wantInk", false);
    paragraph.baseStyle = GetInt(env, object, "baseStyle", 0);
    if (!GetProperty(env, object, "runs", value)) return false;
    bool isTyped = false;
    if (napi_is_typedarray(env, value, &isTyped) != napi_ok || !isTyped) return false;
    napi_typedarray_type type = napi_int8_array;
    size_t infoLength = 0;
    void *data = nullptr;
    napi_value buffer = nullptr;
    size_t byteOffset = 0;
    if (napi_get_typedarray_info(env, value, &type, &infoLength, &data, &buffer, &byteOffset) != napi_ok ||
        type != napi_int32_array) {
        return false;
    }
    // 元素个数取数组自己的 length：方舟的 napi_get_typedarray_info 给出的长度是字节数（Node 给的是元素个数）。
    napi_value lengthValue = nullptr;
    uint32_t count = 0;
    void *bufferData = nullptr;
    size_t bufferLength = 0;
    if (napi_get_named_property(env, value, "length", &lengthValue) != napi_ok ||
        napi_get_value_uint32(env, lengthValue, &count) != napi_ok || count % 3 != 0 ||
        napi_get_arraybuffer_info(env, buffer, &bufferData, &bufferLength) != napi_ok ||
        byteOffset > bufferLength || (bufferLength - byteOffset) / sizeof(int32_t) < count) {
        return false;
    }
    // data 是否已按 byteOffset 前移各实现不一，从 ArrayBuffer 起点自己算。
    const int32_t *runs = reinterpret_cast<const int32_t *>(static_cast<const uint8_t *>(bufferData) + byteOffset);
    paragraph.runs.assign(runs, runs + count);
    return true;
}

class LayoutJob : public AsyncJobBase {
public:
    std::vector<LayoutTextStyle> styles;
    std::vector<LayoutParagraph> paragraphs;
    std::vector<double> result;

    void Execute() override
    {
        std::string failure;
        if (!ReaderNativeLayoutParagraphs(styles, paragraphs, result, failure)) throw std::runtime_error(failure);
    }

    napi_value Resolve(napi_env env) override
    {
        void *data = nullptr;
        napi_value buffer = nullptr;
        napi_value array = nullptr;
        if (napi_create_arraybuffer(env, result.size() * sizeof(double), &data, &buffer) != napi_ok ||
            (!result.empty() && !data) ||
            napi_create_typedarray(env, napi_float64_array, result.size(), buffer, 0, &array) != napi_ok) {
            // 要抛出来才会变成 reject；返回错误对象会被当成结果，这一批正文就排成零行、整段不见。
            throw std::runtime_error("layoutParagraphs: result allocation failed");
        }
        if (!result.empty()) std::memcpy(data, result.data(), result.size() * sizeof(double));
        return array;
    }
};

/** textLayoutUnavailableReason(): string，系统排版接口齐全时为空串。 */
napi_value TextLayoutUnavailable(napi_env env, napi_callback_info)
{
    napi_value result = nullptr;
    napi_create_string_utf8(env, TextLayoutUnavailableReason().c_str(), NAPI_AUTO_LENGTH, &result);
    return result;
}

/**
 * layoutParagraphs(styles: object[], paragraphs: object[]): Promise<Float64Array>
 * 每段依次是 [行数, 段落高, 最长行宽, 每行 8 个数（起, 止, ascender, descender, 行高, 行宽, x, y）…]。
 */
napi_value LayoutParagraphsNapi(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr, nullptr};
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return ThrowError(env, "layoutParagraphs(styles, paragraphs)");
    }
    auto job = std::make_unique<LayoutJob>();
    uint32_t styleCount = 0;
    uint32_t paragraphCount = 0;
    if (napi_get_array_length(env, args[0], &styleCount) != napi_ok ||
        napi_get_array_length(env, args[1], &paragraphCount) != napi_ok) {
        return ThrowError(env, "layoutParagraphs: styles and paragraphs must be arrays");
    }
    job->styles.resize(styleCount);
    for (uint32_t index = 0; index < styleCount; index++) {
        napi_value element = nullptr;
        if (napi_get_element(env, args[0], index, &element) != napi_ok ||
            !ReadStyle(env, element, job->styles[index])) {
            return ThrowError(env, "layoutParagraphs: bad style");
        }
    }
    job->paragraphs.resize(paragraphCount);
    for (uint32_t index = 0; index < paragraphCount; index++) {
        napi_value element = nullptr;
        if (napi_get_element(env, args[1], index, &element) != napi_ok ||
            !ReadParagraph(env, element, job->paragraphs[index])) {
            return ThrowError(env, "layoutParagraphs: bad paragraph");
        }
    }
    return QueueJob(env, "reader_native_layout", std::move(job));
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor descriptors[] = {
        {"nightImageProcess", nullptr, NightImageProcess, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sCreate", nullptr, T2sCreate, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sConvert", nullptr, T2sConvert, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sConvertParts", nullptr, T2sConvertParts, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"textLayoutUnavailableReason", nullptr, TextLayoutUnavailable, nullptr, nullptr, nullptr, napi_default,
            nullptr},
        {"layoutParagraphs", nullptr, LayoutParagraphsNapi, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(descriptors) / sizeof(descriptors[0]), descriptors);
    DefineRippleTurn(env, exports);
    return exports;
}

napi_module g_module = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "reader_native",
    .nm_priv = nullptr,
    .reserved = {0},
};

}  // namespace
}  // namespace reader_native

extern "C" __attribute__((constructor)) void RegisterReaderNativeModule(void)
{
    napi_module_register(&reader_native::g_module);
}
