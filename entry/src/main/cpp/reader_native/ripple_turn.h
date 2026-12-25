#ifndef READER_NATIVE_RIPPLE_TURN_H
#define READER_NATIVE_RIPPLE_TURN_H

#include "napi/native_api.h"

namespace reader_native {

/** 「水波」翻页画布的接口挂到模块上，见 types/libreader_native/index.d.ts 里 ripple 开头的几个函数。 */
napi_status DefineRippleTurn(napi_env env, napi_value exports);

}  // namespace reader_native

#endif  // READER_NATIVE_RIPPLE_TURN_H
