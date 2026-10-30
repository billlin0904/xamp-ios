#include <base/base.h>
#ifdef XAMP_OS_IOS
// Public-API-only support for the first iOS core profile.
#include <base/memory.h>
#include <base/vmmemlock.h>
#include <cstring>
#include <cstdlib>
#include <utility>

XAMP_BASE_NAMESPACE_BEGIN
void* alignedMalloc(size_t size, size_t alignment) {
    void* result = nullptr;
    return posix_memalign(&result, alignment, size) == 0 ? result : nullptr;
}
void alignedFree(void* value) { std::free(value); }
void stackFree(void*) {}

// iOS manages resident memory. Pre-touch preallocated audio buffers without
// requiring a privileged page lock or using private Darwin synchronization.
VmMemLock::VmMemLock() = default;
VmMemLock::~VmMemLock() = default;
void VmMemLock::lock(void* address, size_t size) {
    if (address && size) std::memset(address, 0, size);
}
void VmMemLock::unlock() { address_ = nullptr; size_ = 0; }
VmMemLock& VmMemLock::operator=(VmMemLock&& other) {
    if (this != &other) { unlock(); other.unlock(); }
    return *this;
}
XAMP_BASE_NAMESPACE_END

#endif // XAMP_OS_IOS
