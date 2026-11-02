# XAMP build adapter. MeCab sources remain unmodified; BSD license in BSD.
cmake_minimum_required(VERSION 3.24)
project(XampMeCab LANGUAGES CXX)
set(MECAB_SOURCES viterbi tagger utils eval iconv_utils dictionary_rewriter
    dictionary_generator dictionary_compiler context_id connector nbest_generator
    writer string_buffer param tokenizer char_property dictionary feature_index
    lbfgs learner_tagger learner libmecab)
list(TRANSFORM MECAB_SOURCES PREPEND "src/")
list(TRANSFORM MECAB_SOURCES APPEND ".cpp")
add_library(xamp_mecab STATIC ${MECAB_SOURCES})
set_target_properties(xamp_mecab PROPERTIES CXX_STANDARD 11 CXX_STANDARD_REQUIRED YES)
target_include_directories(xamp_mecab PUBLIC src PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
configure_file(config.h.xamp "${CMAKE_CURRENT_BINARY_DIR}/config.h" COPYONLY)
target_compile_definitions(xamp_mecab PRIVATE HAVE_CONFIG_H DIC_VERSION=102 MECAB_DEFAULT_RC="/dev/null")
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    target_compile_definitions(xamp_mecab PRIVATE MECAB_USE_UTF8_ONLY)
else()
    target_compile_definitions(xamp_mecab PRIVATE HAVE_ICONV)
    target_link_libraries(xamp_mecab PRIVATE iconv)
    add_executable(xamp-mecab-dict-index src/mecab-dict-index.cpp)
    target_link_libraries(xamp-mecab-dict-index PRIVATE xamp_mecab)
endif()
