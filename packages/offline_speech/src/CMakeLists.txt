# Builds whisper.cpp and Convora's small C layer over it.
#
# ggml's processor code is built once per ARM generation, and the best one
# for the phone is loaded at run time (see offline_speech.cpp): a plain
# build is several times slower, and one for new phones crashes on old ones.
cmake_minimum_required(VERSION 3.22)
project(offline_speech LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE OR CMAKE_BUILD_TYPE STREQUAL "Debug")
  # Unoptimized, it's too slow to be of any use, even in a debug app.
  set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "" FORCE)
endif()

# Every library in one place, where Gradle looks for them.
if(ANDROID)
  set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_LIBRARY_OUTPUT_DIRECTORY})
endif()

set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
set(WHISPER_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_SERVER OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
set(GGML_LLAMAFILE OFF CACHE BOOL "" FORCE)
set(GGML_BACKEND_DL ON CACHE BOOL "" FORCE)
set(GGML_CPU_ALL_VARIANTS ON CACHE BOOL "" FORCE)

# whisper.cpp 1.9.6, by commit and checksum.
include(FetchContent)
FetchContent_Declare(whispercpp
  URL https://github.com/ggml-org/whisper.cpp/archive/96ec4d9823e9d0211944172da35f9f29134af990.tar.gz
  URL_HASH SHA256=4d46e659151f31535b3947e322a58b0c604d3cbe93dfb284294e989a19d25ad7
)
FetchContent_MakeAvailable(whispercpp)

add_library(offline_speech SHARED offline_speech.cpp)
target_link_libraries(offline_speech PRIVATE whisper ggml)
# The speech detector (Silero VAD 6.2.0, MIT) that comes with whisper.cpp's
# source, put into the library itself: it's under 1 MB.
target_compile_definitions(offline_speech PRIVATE
  OS_VAD_FILE="${whispercpp_SOURCE_DIR}/models/for-tests-silero-v6.2.0-ggml.bin")
if(ANDROID)
  target_link_libraries(offline_speech PRIVATE log dl)
else()
  target_link_libraries(offline_speech PRIVATE dl)
endif()
