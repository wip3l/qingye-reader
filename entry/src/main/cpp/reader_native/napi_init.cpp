// 阅读器的原生计算：夜间插图的调暗/反色、繁→简转换。都在原生后台线程算，不占 UI 主线程；
// 结果与对应的 ArkTS 实现逐字节/逐字一致（见 scripts/reader-native-parity-check.mjs 的比对）。

#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "napi/native_api.h"
#include "napi_util.h"
#include "night_image.h"
#include "t2s_dictionary.h"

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

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor descriptors[] = {
        {"nightImageProcess", nullptr, NightImageProcess, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sCreate", nullptr, T2sCreate, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sConvert", nullptr, T2sConvert, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"t2sConvertParts", nullptr, T2sConvertParts, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(descriptors) / sizeof(descriptors[0]), descriptors);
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
