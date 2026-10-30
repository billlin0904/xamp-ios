#pragma once

#include <base/base.h>
#include <atomic>
#include <cstdlib>

XAMP_BASE_NAMESPACE_BEGIN
inline void cpuRelax() noexcept { __asm__ __volatile__("yield"); }
inline void assertFailed(const char*, const char*, unsigned) { std::abort(); }
XAMP_BASE_NAMESPACE_END
