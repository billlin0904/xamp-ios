#pragma once
#include <base/furigana.h>
#include <memory>

XAMP_BASE_NAMESPACE_BEGIN
namespace ios {
/// iOS port of the desktop MeCab/IPADIC reading and okurigana-trimming path.
/// The caller supplies the bundle path; no dylib loading or global dictionary path.
class FuriganaReader final {
public:
    explicit FuriganaReader(const std::string& directory);
    ~FuriganaReader();
    std::vector<FuriganaEntity> convert(const std::wstring& text);
private:
    class Impl;
    std::unique_ptr<Impl> impl_;
};
}
XAMP_BASE_NAMESPACE_END
