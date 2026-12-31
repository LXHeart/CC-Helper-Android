cmake_minimum_required(VERSION 3.22)
if(NOT CC_SOURCE_CACHE)
    set(CC_SOURCE_CACHE "$ENV{CC_SOURCE_CACHE}")
endif()
if(NOT CC_SOURCE_CACHE)
    set(CC_SOURCE_CACHE "$ENV{HOME}/.cache/cc-helper/native")
endif()

include("${CMAKE_CURRENT_LIST_DIR}/pinned_file.cmake")
pinned_file(llama.tar.gz https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/tags/b7870
    248c4cf66995c1dbe89221a9ee13c6b94767487a538788e15f4018e9e0a3325d)
pinned_file(onnxruntime_c_api.h https://raw.githubusercontent.com/microsoft/onnxruntime/v1.20.1/include/onnxruntime/core/session/onnxruntime_c_api.h
    573a117ae6b83ead7f53da6cedaa0d7b7d9cdb45c0ba4726bac9081e67696a82)
