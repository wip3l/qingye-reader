#include "napi_util.h"

namespace reader_native {

napi_value ThrowError(napi_env env, const char *message)
{
    napi_throw_error(env, nullptr, message);
    return nullptr;
}

napi_value MakeError(napi_env env, const std::string &message)
{
    napi_value text = nullptr;
    napi_value error = nullptr;
    napi_create_string_utf8(env, message.c_str(), message.size(), &text);
    napi_create_error(env, nullptr, text, &error);
    return error;
}

bool ReadUtf16(napi_env env, napi_value value, std::u16string &out)
{
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_string) return false;
    size_t length = 0;
    if (napi_get_value_string_utf16(env, value, nullptr, 0, &length) != napi_ok) return false;
    out.resize(length);
    if (length == 0) return true;
    // 缓冲区要多留一个结尾的 0，否则最后一个码元会被截掉。
    std::u16string buffer(length + 1, u'\0');
    size_t copied = 0;
    if (napi_get_value_string_utf16(env, value, buffer.data(), buffer.size(), &copied) != napi_ok ||
        copied != length) {
        return false;
    }
    out.assign(buffer.data(), length);
    return true;
}

napi_value MakeUtf16(napi_env env, const std::u16string &text)
{
    napi_value result = nullptr;
    napi_create_string_utf16(env, text.data(), text.size(), &result);
    return result;
}

bool AsyncJobBase::Hold(napi_env env, napi_value value)
{
    napi_ref ref = nullptr;
    if (napi_create_reference(env, value, 1, &ref) != napi_ok) return false;
    refs_.push_back(ref);
    return true;
}

void AsyncJobBase::Release(napi_env env)
{
    for (napi_ref ref : refs_) napi_delete_reference(env, ref);
    refs_.clear();
}

namespace {

struct QueuedJob {
    std::unique_ptr<AsyncJobBase> job;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
};

void ExecuteQueued(napi_env /*env*/, void *data)
{
    auto *queued = static_cast<QueuedJob *>(data);
    AsyncJobBase *job = queued->job.get();
    try {
        job->Execute();
        job->ok = true;
    } catch (const std::exception &error) {
        job->ok = false;
        job->error = error.what();
    } catch (...) {
        job->ok = false;
        job->error = "native job failed";
    }
}

void CompleteQueued(napi_env env, napi_status status, void *data)
{
    auto *queued = static_cast<QueuedJob *>(data);
    AsyncJobBase *job = queued->job.get();
    napi_value result = nullptr;
    std::string error;
    if (status != napi_ok) {
        error = "native job cancelled";
    } else if (!job->ok) {
        error = job->error.empty() ? "native job failed" : job->error;
    } else {
        try {
            result = job->Resolve(env);
            if (!result) error = "native job produced no result";
        } catch (const std::exception &caught) {
            error = caught.what();
        } catch (...) {
            error = "native job failed";
        }
    }
    if (error.empty()) {
        napi_resolve_deferred(env, queued->deferred, result);
    } else {
        napi_reject_deferred(env, queued->deferred, MakeError(env, error));
    }
    job->Release(env);
    napi_delete_async_work(env, queued->work);
    delete queued;
}

}  // namespace

napi_value QueueJob(napi_env env, const char *name, std::unique_ptr<AsyncJobBase> job, napi_qos_t qos)
{
    auto *queued = new QueuedJob();
    queued->job = std::move(job);
    napi_value promise = nullptr;
    if (napi_create_promise(env, &queued->deferred, &promise) != napi_ok) {
        queued->job->Release(env);
        delete queued;
        return ThrowError(env, "native promise failed");
    }
    napi_value resource = nullptr;
    napi_create_string_utf8(env, name, NAPI_AUTO_LENGTH, &resource);
    if (napi_create_async_work(env, nullptr, resource, ExecuteQueued, CompleteQueued, queued, &queued->work) !=
            napi_ok ||
        napi_queue_async_work_with_qos(env, queued->work, qos) != napi_ok) {
        if (queued->work) napi_delete_async_work(env, queued->work);
        napi_reject_deferred(env, queued->deferred, MakeError(env, "native job could not be queued"));
        queued->job->Release(env);
        delete queued;
    }
    return promise;
}

}  // namespace reader_native
