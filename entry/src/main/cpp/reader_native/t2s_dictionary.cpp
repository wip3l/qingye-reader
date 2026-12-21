#include "t2s_dictionary.h"

#include <algorithm>

namespace reader_native {
namespace {

/** String.prototype.trim 去掉的字符：WhiteSpace（含 Zs 类）与 LineTerminator。 */
bool IsJsTrimmable(char16_t c)
{
    switch (c) {
        case 0x0009: case 0x000A: case 0x000B: case 0x000C: case 0x000D: case 0x0020: case 0x00A0:
        case 0x1680: case 0x2028: case 0x2029: case 0x202F: case 0x205F: case 0x3000: case 0xFEFF:
            return true;
        default:
            return c >= 0x2000 && c <= 0x200A;
    }
}

std::u16string_view JsTrim(std::u16string_view text)
{
    size_t start = 0;
    size_t end = text.size();
    while (start < end && IsJsTrimmable(text[start])) start++;
    while (end > start && IsJsTrimmable(text[end - 1])) end--;
    return text.substr(start, end - start);
}

bool IsHighSurrogate(char16_t c) { return c >= 0xD800 && c <= 0xDBFF; }
bool IsLowSurrogate(char16_t c) { return c >= 0xDC00 && c <= 0xDFFF; }

}  // namespace

std::unique_ptr<T2sDictionary> T2sDictionary::Build(std::u16string_view characters, std::u16string_view phrases,
    std::string &error)
{
    std::unique_ptr<T2sDictionary> dictionary(new T2sDictionary());
    dictionary->Add(characters);
    dictionary->Add(phrases);
    if (dictionary->entries_.size() < 1000) {
        error = "简繁字典不完整";
        return nullptr;
    }
    return dictionary;
}

void T2sDictionary::Set(std::u16string_view source, std::u16string_view target)
{
    storage_.push_back(std::make_unique<std::u16string>(target));
    const std::u16string_view targetView(*storage_.back());
    auto found = entries_.find(source);
    if (found != entries_.end()) {
        // Map.set 覆盖：键不变，换成后读到的译文。
        found->second = targetView;
    } else {
        storage_.push_back(std::make_unique<std::u16string>(source));
        const std::u16string_view sourceView(*storage_.back());
        entries_.emplace(sourceView, targetView);
        uint32_t &longest = maxLengthByFirst_[sourceView[0]];
        longest = std::max<uint32_t>(longest, static_cast<uint32_t>(sourceView.size()));
    }
    maxLength_ = std::max(maxLength_, source.size());
}

void T2sDictionary::Add(std::u16string_view raw)
{
    // raw.split(/\r?\n/)：按 \n 切开，紧挨在 \n 前的一个 \r 一起去掉；最后一段后面没有 \n，不去 \r。
    size_t lineStart = 0;
    while (lineStart <= raw.size()) {
        const size_t newline = raw.find(u'\n', lineStart);
        const bool hasNewline = newline != std::u16string_view::npos;
        size_t lineEnd = hasNewline ? newline : raw.size();
        if (hasNewline && lineEnd > lineStart && raw[lineEnd - 1] == u'\r') lineEnd--;
        const std::u16string_view line = raw.substr(lineStart, lineEnd - lineStart);
        lineStart = hasNewline ? newline + 1 : raw.size() + 1;

        if (line.empty() || line[0] == u'#') continue;
        const size_t tab = line.find(u'\t');
        if (tab == std::u16string_view::npos || tab == 0) continue;
        const std::u16string_view source = line.substr(0, tab);
        const std::u16string_view rest = JsTrim(line.substr(tab + 1));
        const size_t space = rest.find(u' ');
        const std::u16string_view target = space == std::u16string_view::npos ? rest : rest.substr(0, space);
        if (target.empty()) continue;
        Set(source, target);
    }
}

std::u16string T2sDictionary::Convert(std::u16string_view text, bool sameLength) const
{
    std::u16string output;
    output.reserve(text.size());
    const size_t length = text.size();
    size_t offset = 0;
    while (offset < length) {
        bool matched = false;
        const size_t longest = std::min<size_t>(maxLengthByFirst_[text[offset]], length - offset);
        for (size_t size = longest; size > 0; size--) {
            auto found = entries_.find(text.substr(offset, size));
            if (found != entries_.end() && (!sameLength || found->second.size() == size)) {
                output.append(found->second);
                offset += size;
                matched = true;
                break;
            }
        }
        if (!matched) {
            // codePointAt：高代理后面紧跟低代理时是一个码位，一起拷；其余一次一个码元。
            const size_t size = IsHighSurrogate(text[offset]) && offset + 1 < length &&
                IsLowSurrogate(text[offset + 1]) ? 2 : 1;
            output.append(text.substr(offset, size));
            offset += size;
        }
    }
    return output;
}

}  // namespace reader_native
