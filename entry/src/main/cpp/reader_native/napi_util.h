#ifndef READER_NATIVE_NAPI_UTIL_H
#define READER_NATIVE_NAPI_UTIL_H

#include <exception>
#include <memory>
#include <string>
#include <vector>

#include "napi/native_api.h"

namespace reader_native {

napi_value ThrowError(napi_env env, const char *message);
napi_value MakeError(napi_env env, const std::string &message);
bool ReadUtf16(napi_env env, napi_value value, std::u16string &out);
napi_value MakeUtf16(napi_env env, const std::u16string &text);

/**
 * 在原生后台线程跑一件事，用 Promise 交回结果。
 *
 * Job 要提供：
 *   void Execute();                 // 后台线程，可以抛异常（变成 reject）；不能碰 napi_env
 *   napi_value Resolve(napi_env);   // 回到 JS 线程，返回 resolve 的值
 * 需要在后台读写的 JS 对象（ArrayBuffer 等）用 Hold 留住，做完才放开，期间不会被回收。
 * 异常一律在原生侧接住：后台线程里没接住的 C++ 异常会让整个应用闪退。
 */
class AsyncJobBase {
public:
    virtual ~AsyncJobBase() = default;
    virtual void Execute() = 0;
    virtual napi_value Resolve(napi_env env) = 0;

    bool Hold(napi_env env, napi_value value);
    void Release(napi_env env);

    std::string error;
    bool ok = false;

private:
    std::vector<napi_ref> refs_;
};

/** 排进后台队列；失败时返回已 reject 的 Promise。job 的所有权交给这里。 */
napi_value QueueJob(napi_env env, const char *name, std::unique_ptr<AsyncJobBase> job,
    napi_qos_t qos = napi_qos_user_initiated);

}  // namespace reader_native

#endif  // READER_NATIVE_NAPI_UTIL_H
