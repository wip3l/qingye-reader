#ifndef READER_NATIVE_T2S_DICTIONARY_H
#define READER_NATIVE_T2S_DICTIONARY_H

#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

namespace reader_native {

/**
 * 繁→简字典（OpenCC 的 TSCharacters + TSPhrases），行为与 aiengine 的 ComicChineseDictionary 逐字一致：
 * 按行读“原文\t候选 候选…”，候选取第一项，后读到的同名条目覆盖前面的；转换时从每个位置起按最长匹配，
 * sameLength 只用转换前后 UTF-16 长度相同的条目，没匹配上就原样拷一个码位。
 *
 * 文本一律是 UTF-16 码元，下标与 ArkTS 字符串一致。建好后只读，可在多个线程同时转换。
 */
class T2sDictionary {
public:
    /** 两份文本都读完后条目少于 1000 条时返回 nullptr（字典不完整），error 写原因。 */
    static std::unique_ptr<T2sDictionary> Build(std::u16string_view characters, std::u16string_view phrases,
        std::string &error);

    std::u16string Convert(std::u16string_view text, bool sameLength) const;

    size_t Size() const { return entries_.size(); }
    size_t MaxLength() const { return maxLength_; }

private:
    void Add(std::u16string_view raw);
    void Set(std::u16string_view source, std::u16string_view target);

    /** 条目的原文与译文都放在这里，map 只存指向它们的 view，查找时不用为每个候选长度新建字符串。 */
    std::vector<std::unique_ptr<std::u16string>> storage_;
    std::unordered_map<std::u16string_view, std::u16string_view> entries_;
    /** 以某个码元开头的条目最长有多长，更长的候选不必查。 */
    std::vector<uint32_t> maxLengthByFirst_ = std::vector<uint32_t>(0x10000, 0);
    size_t maxLength_ = 1;
};

}  // namespace reader_native

#endif  // READER_NATIVE_T2S_DICTIONARY_H
