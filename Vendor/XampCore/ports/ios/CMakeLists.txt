cmake_minimum_required(VERSION 3.24)
project(XampIOSCore LANGUAGES C CXX OBJCXX)
if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    message(FATAL_ERROR "Use the iOS toolchain (CMAKE_SYSTEM_NAME=iOS)")
endif()
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_STANDARD 23)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
get_filename_component(XAMP_ROOT "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
set(XAMP_TAGLIB_SOURCE_DIR "${XAMP_ROOT}/thirdparty/taglib" CACHE PATH "TagLib source tree")
set(XAMP_SPDLOG_INCLUDE_DIR "${XAMP_ROOT}/thirdparty/spdlog/include" CACHE PATH "fmt headers used by base headers")
if(NOT EXISTS "${XAMP_TAGLIB_SOURCE_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "Provide the vendored TagLib source tree")
endif()
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(BUILD_BINDINGS OFF CACHE BOOL "" FORCE)
set(BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(BUILD_FRAMEWORK OFF CACHE BOOL "" FORCE)
add_subdirectory("${XAMP_TAGLIB_SOURCE_DIR}" "${CMAKE_BINARY_DIR}/taglib")

# Source-built, pinned iOS resamplers (no host Homebrew binaries).
set(BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WITH_OPENMP OFF CACHE BOOL "" FORCE)
set(WITH_LSR_BINDINGS OFF CACHE BOOL "" FORCE)
set(WITH_CR32S OFF CACHE BOOL "" FORCE)
set(WITH_CR64S OFF CACHE BOOL "" FORCE)
set(LIBSAMPLERATE_EXAMPLES OFF CACHE BOOL "" FORCE)
set(LIBSAMPLERATE_INSTALL OFF CACHE BOOL "" FORCE)
list(APPEND CMAKE_MODULE_PATH "${XAMP_ROOT}/thirdparty/soxr/cmake/Modules")
add_subdirectory("${XAMP_ROOT}/thirdparty/soxr" "${CMAKE_BINARY_DIR}/soxr")
add_subdirectory("${XAMP_ROOT}/thirdparty/libsamplerate" "${CMAKE_BINARY_DIR}/libsamplerate")

# Only the static runtime is built for iOS. Dictionary tools run on the Mac.
set(OPENCC_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
set(BUILD_OPENCC_JIEBA_PLUGIN OFF CACHE BOOL "" FORCE)
set(ENABLE_GTEST OFF CACHE BOOL "" FORCE)
set(ENABLE_BENCHMARK OFF CACHE BOOL "" FORCE)
add_subdirectory("${XAMP_ROOT}/thirdparty/opencc" "${CMAKE_BINARY_DIR}/opencc" EXCLUDE_FROM_ALL)
add_subdirectory("${XAMP_ROOT}/thirdparty/mecab" "${CMAKE_BINARY_DIR}/mecab")

add_library(xamp_base STATIC
    "${XAMP_ROOT}/src/xamp_base/src/audioformat.cpp"
    "${XAMP_ROOT}/src/xamp_base/src/trackinfo.cpp"
    "${XAMP_ROOT}/src/xamp_base/src/ios/ios_support.cpp"
    "${XAMP_ROOT}/src/xamp_base/src/ios/furigana.cpp")
target_include_directories(xamp_base PUBLIC "${XAMP_ROOT}/src/xamp_base/include" "${XAMP_SPDLOG_INCLUDE_DIR}")
target_link_libraries(xamp_base PUBLIC xamp_mecab "-framework CoreFoundation")
add_library(xamp_metadata STATIC "${XAMP_ROOT}/src/xamp_metadata/src/taglibmetareader.cpp")
target_include_directories(xamp_metadata PUBLIC "${XAMP_ROOT}/src/xamp_metadata/include")
target_include_directories(xamp_metadata PRIVATE
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib" "${CMAKE_BINARY_DIR}/taglib"
    "${CMAKE_BINARY_DIR}/taglib/taglib"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/toolkit"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/mpeg"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/mpeg/id3v2"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/mp4"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/flac"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/ogg"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/ape"
    "${XAMP_TAGLIB_SOURCE_DIR}/taglib/riff")
target_link_libraries(xamp_metadata PUBLIC xamp_base PRIVATE tag)
add_library(pcm_dsd_ios STATIC "${XAMP_ROOT}/src/thirdparty/pcm_dsd_converter/src/pcm_dsd_converter.c")
target_include_directories(pcm_dsd_ios PUBLIC "${XAMP_ROOT}/src/thirdparty/pcm_dsd_converter/include")
target_compile_definitions(pcm_dsd_ios PRIVATE PCM_DSD_BUILD PCM_DSD_USE_ACCELERATE PCM_DSD_USE_NEON)
target_compile_options(pcm_dsd_ios PRIVATE -O3 -ffp-contract=off -fno-fast-math -fno-builtin-sin -fno-builtin-cos)
target_link_libraries(pcm_dsd_ios PUBLIC "-framework Accelerate")
add_library(xamp_stream STATIC "${XAMP_ROOT}/src/xamp_stream/src/ios/pcmfilestream.cpp"
    "${XAMP_ROOT}/src/xamp_stream/src/ios/dsd64stream.cpp")
target_include_directories(xamp_stream PUBLIC "${XAMP_ROOT}/src/xamp_stream/include")
target_include_directories(xamp_stream PRIVATE "${XAMP_ROOT}/thirdparty/soxr/src" "${XAMP_ROOT}/thirdparty/r8brain")
target_link_libraries(xamp_stream PUBLIC soxr samplerate pcm_dsd_ios xamp_base "-framework AudioToolbox" "-framework CoreFoundation")
add_library(xamp_output_device STATIC "${XAMP_ROOT}/src/xamp_output_device/src/ios/remoteiooutput.cpp")
target_include_directories(xamp_output_device PUBLIC "${XAMP_ROOT}/src/xamp_output_device/include")
target_link_libraries(xamp_output_device PUBLIC xamp_base "-framework AudioToolbox")
add_library(xamp_player STATIC "${XAMP_ROOT}/src/xamp_player/src/ios/pcmplayer.cpp")
target_include_directories(xamp_player PUBLIC "${XAMP_ROOT}/src/xamp_player/include")
target_link_libraries(xamp_player PUBLIC xamp_stream xamp_output_device xamp_metadata)
add_library(XampCore STATIC XAMPCore.mm)
target_include_directories(XampCore PUBLIC "${CMAKE_CURRENT_LIST_DIR}/include")
target_compile_options(XampCore PRIVATE -fobjc-arc)
target_link_libraries(XampCore PUBLIC xamp_player OpenCC::OpenCC "-framework Foundation" "-framework AVFoundation")
