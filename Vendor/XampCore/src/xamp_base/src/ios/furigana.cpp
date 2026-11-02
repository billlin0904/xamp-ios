#include <base/ios/furigana.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mecab.h>
#include <stdexcept>

XAMP_BASE_NAMESPACE_BEGIN
namespace ios {
namespace {
static_assert(sizeof(wchar_t) == 4);
std::wstring wide(const std::string& text) {
    auto value = CFStringCreateWithBytes(nullptr, reinterpret_cast<const UInt8*>(text.data()), text.size(), kCFStringEncodingUTF8, false);
    if (!value) throw std::runtime_error("Invalid UTF-8 from MeCab");
    const auto length = CFStringGetLength(value);
    std::wstring output(length, L'\0');
    CFIndex used = 0;
    CFStringGetBytes(value, CFRangeMake(0, length), kCFStringEncodingUTF32LE, 0, false,
        reinterpret_cast<UInt8*>(output.data()), output.size() * sizeof(wchar_t), &used);
    CFRelease(value); output.resize(used / sizeof(wchar_t)); return output;
}
std::string utf8(const std::wstring& text) {
    auto value = CFStringCreateWithBytes(nullptr, reinterpret_cast<const UInt8*>(text.data()), text.size() * sizeof(wchar_t), kCFStringEncodingUTF32LE, false);
    if (!value) throw std::runtime_error("Invalid Unicode lyric text");
    const auto length = CFStringGetLength(value);
    std::string output(CFStringGetMaximumSizeForEncoding(length, kCFStringEncodingUTF8), '\0');
    CFIndex used = 0;
    CFStringGetBytes(value, CFRangeMake(0, length), kCFStringEncodingUTF8, 0, false,
        reinterpret_cast<UInt8*>(output.data()), output.size(), &used);
    CFRelease(value); output.resize(used); return output;
}
bool hasKanji(const std::wstring& text) {
    return std::any_of(text.begin(), text.end(), [](wchar_t c) {
        return (c >= 0x3400 && c <= 0x9fff) || (c >= 0xf900 && c <= 0xfaff) ||
            (c >= 0x20000 && c <= 0x323af) || c == 0x3005;
    });
}
std::wstring hiragana(const std::string& katakana) {
    auto source = CFStringCreateWithBytes(nullptr, reinterpret_cast<const UInt8*>(katakana.data()), katakana.size(), kCFStringEncodingUTF8, false);
    if (!source) return {};
    auto value = CFStringCreateMutableCopy(nullptr, 0, source); CFRelease(source);
    // Public Core Foundation replaces the desktop ICU dylib loader.
    if (!CFStringTransform(value, nullptr, kCFStringTransformHiraganaKatakana, true)) { CFRelease(value); return {}; }
    std::string bytes(CFStringGetMaximumSizeForEncoding(CFStringGetLength(value), kCFStringEncodingUTF8), '\0');
    CFIndex used = 0;
    CFStringGetBytes(value, CFRangeMake(0, CFStringGetLength(value)), kCFStringEncodingUTF8, 0, false,
        reinterpret_cast<UInt8*>(bytes.data()), bytes.size(), &used);
    CFRelease(value); bytes.resize(used); return wide(bytes);
}
std::string readingField(const char* features) {
    std::string field; int index = 0; bool quoted = false;
    for (const char* p = features; *p; ++p) {
        if (*p == '"') { quoted = !quoted; continue; }
        if (*p == ',' && !quoted) { if (index == 7) return field; ++index; field.clear(); }
        else { field += *p; }
    }
    return index == 7 ? field : std::string{};
}
}
class FuriganaReader::Impl {
public:
    explicit Impl(const std::string& directory) {
        std::vector<std::string> args{"xamp", "-r", directory + "/mecabrc", "-d", directory};
        std::vector<char*> argv;
        for (auto& arg : args) argv.push_back(arg.data());
        tagger.reset(MeCab::createTagger(static_cast<int>(argv.size()), argv.data()));
        if (!tagger) throw std::runtime_error(MeCab::getTaggerError());
        auto info = tagger->dictionary_info();
        if (!info || (std::string(info->charset) != "UTF-8" && std::string(info->charset) != "utf8"))
            throw std::runtime_error("XAMP requires a UTF-8 MeCab dictionary");
    }
    std::unique_ptr<MeCab::Tagger> tagger;
};
FuriganaReader::FuriganaReader(const std::string& directory) : impl_(std::make_unique<Impl>(directory)) {}
FuriganaReader::~FuriganaReader() = default;
std::vector<FuriganaEntity> FuriganaReader::convert(const std::wstring& text) {
    if (text.empty()) return {};
    const auto input = utf8(text);
    const auto* node = impl_->tagger->parseToNode(input.data(), input.size());
    if (!node) throw std::runtime_error(impl_->tagger->what());
    std::vector<FuriganaEntity> result;
    size_t position = 0;
    for (; node; node = node->next) {
        if (node->stat == MECAB_BOS_NODE || node->stat == MECAB_EOS_NODE) continue;
        auto surface = wide(std::string(node->surface, node->length));
        const auto found = text.find(surface, position);
        if (found == std::wstring::npos) throw std::runtime_error("MeCab lyric alignment mismatch");
        if (found > position) result.emplace_back(text.substr(position, found - position));
        auto reading = hasKanji(surface) ? readingField(node->feature) : std::string{};
        auto ruby = reading.empty() || reading == "*" ? std::wstring{} : hiragana(reading);
        // Same okurigana suffix trimming as the desktop converter; preserve the suffix.
        size_t overlap = 0;
        while (overlap < surface.size() && overlap < ruby.size() &&
               surface[surface.size() - 1 - overlap] == ruby[ruby.size() - 1 - overlap]) ++overlap;
        const auto baseLength = surface.size() - overlap;
        if (!ruby.empty() && baseLength > 0 && ruby != surface) {
            result.emplace_back(surface.substr(0, baseLength), ruby.substr(0, ruby.size() - overlap));
            if (overlap) result.emplace_back(surface.substr(baseLength));
        } else { result.emplace_back(surface); }
        position = found + surface.size();
    }
    if (position < text.size()) result.emplace_back(text.substr(position));
    return result;
}
}
XAMP_BASE_NAMESPACE_END
