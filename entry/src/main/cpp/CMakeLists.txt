cmake_minimum_required(VERSION 3.5.0)
project(entry_native)

# 听书字幕：本地音频解码成 16 kHz 单声道 PCM，供字幕 Worker 做语音识别。
add_library(subtitle_audio SHARED subtitle_audio.cpp)
target_compile_features(subtitle_audio PRIVATE cxx_std_17)
target_compile_options(subtitle_audio PRIVATE -O2 -Wall -Wextra)
target_link_libraries(subtitle_audio PUBLIC
    libace_napi.z.so
    libnative_media_codecbase.so
    libnative_media_core.so
    libnative_media_acodec.so
    libnative_media_avdemuxer.so
    libnative_media_avsource.so)


# 阅读器的原生部分：夜间插图调暗/反色、繁→简在原生后台线程算，结果与 ArkTS 实现逐字节一致；「水波」翻页的画布在
# UI 线程画。
# 关掉乘加融合，浮点运算顺序与 ArkTS 相同。
add_library(reader_native SHARED
    reader_native/napi_init.cpp
    reader_native/napi_util.cpp
    reader_native/night_image.cpp
    reader_native/ripple_mesh.cpp
    reader_native/ripple_turn.cpp
    reader_native/t2s_dictionary.cpp
    reader_native/text_layout.cpp)
target_compile_features(reader_native PRIVATE cxx_std_17)
target_compile_options(reader_native PRIVATE -O2 -ffp-contract=off -fvisibility=hidden -Wall -Wextra)
target_link_libraries(reader_native PUBLIC
    libace_napi.z.so
    libace_ndk.z.so
    libnative_drawing.so
    libpixelmap.so)
