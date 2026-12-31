// These entry points are serialized by LocalModels. Only cancellation runs concurrently.
#include "llama.h"
#include "mtmd-helper.h"
#include <functional>
#include "onnxruntime_c_api.h"
#include <atomic>
#include <cmath>
#include <dlfcn.h>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
std::atomic<int64_t> generation{0};
// A timed-out headless review must not invalidate a queued foreground request.
std::atomic<int64_t> cancelledReview{0};
thread_local int64_t activeReview = 0;
int threads = 2;
void require(bool ok) {
    if (!ok) throw std::runtime_error("inference");
}

const OrtApi* runtime() {
#ifdef __ANDROID__
    const char* name = "libonnxruntime.so";
#else
    const char* name = getenv("CC_ORT");
#endif
    auto handle = dlopen(name, RTLD_NOW | RTLD_LOCAL);
    require(handle != nullptr);
    auto get = reinterpret_cast<decltype(&OrtGetApiBase)>(dlsym(handle, "OrtGetApiBase"));
    require(get != nullptr);
    auto api = get()->GetApi(ORT_API_VERSION);
    require(api != nullptr);
    return api;
}

struct Encoder {
    const OrtApi& api;
    OrtEnv* env = nullptr;
    OrtSession* session = nullptr;
    OrtMemoryInfo* info = nullptr;
    explicit Encoder(const OrtApi& a): api(a) {}
    ~Encoder() {
        api.ReleaseSession(session);
        api.ReleaseMemoryInfo(info);
        api.ReleaseEnv(env);
    }
    void check(OrtStatus* status) {
        if (!status) return;
        api.ReleaseStatus(status);
        require(false);
    }
    void load(const char* path) {
        check(api.CreateEnv(ORT_LOGGING_LEVEL_FATAL, "cc", &env));
        OrtSessionOptions* options = nullptr;
        check(api.CreateSessionOptions(&options));
        std::unique_ptr<OrtSessionOptions, decltype(api.ReleaseSessionOptions)> guard(options, api.ReleaseSessionOptions);
        check(api.SetIntraOpNumThreads(options, threads));
        check(api.CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &info));
        check(api.CreateSession(env, path, options, &session));
    }
    std::vector<float> encode(std::vector<int64_t>& ids) {
        const auto n = ids.size();
        require(n >= 2 && n <= 512);
        std::vector<int64_t> mask(n, 1), types(n, 0);
        const int64_t shape[] = {1, static_cast<int64_t>(n)};
        const char* names[] = {"input_ids", "attention_mask", "token_type_ids"};
        const char* output = "last_hidden_state";
        auto tensor = [&](int64_t* data) {
            OrtValue* value = nullptr;
            check(api.CreateTensorWithDataAsOrtValue(info, data, n*sizeof(int64_t), shape, 2,
                  ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &value));
            return std::unique_ptr<OrtValue, decltype(api.ReleaseValue)>(value, api.ReleaseValue);
        };
        auto a = tensor(ids.data()), b = tensor(mask.data()), c = tensor(types.data());
        const OrtValue* inputs[] = {a.get(), b.get(), c.get()};
        OrtValue* result = nullptr;
        check(api.Run(session, nullptr, names, inputs, 3, &output, 1, &result));
        std::unique_ptr<OrtValue, decltype(api.ReleaseValue)> guard(result, api.ReleaseValue);
        // Pinned FP32 BGE output [1, sequence, 512]. Normalize first token only.
        OrtTensorTypeAndShapeInfo* outputInfo = nullptr;
        check(api.GetTensorTypeAndShape(result, &outputInfo));
        std::unique_ptr<OrtTensorTypeAndShapeInfo, decltype(api.ReleaseTensorTypeAndShapeInfo)>
            description(outputInfo, api.ReleaseTensorTypeAndShapeInfo);
        ONNXTensorElementDataType type;
        size_t rank;
        int64_t dims[3];
        check(api.GetTensorElementType(outputInfo, &type));
        check(api.GetDimensionsCount(outputInfo, &rank));
        require(type == ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT && rank == 3);
        check(api.GetDimensions(outputInfo, dims, rank));
        require(dims[0] == 1 && dims[1] == shape[1] && dims[2] == 512);
        void* data = nullptr;
        check(api.GetTensorMutableData(result, &data));
        auto first = static_cast<float*>(data);
        std::vector<float> cls(first, first + 512);
        double norm = 0;
        for (float f : cls) norm += f*f;
        require(norm > 0 && std::isfinite(norm));
        for (float& f : cls) f /= std::sqrt(norm);
        return cls;
    }
};
std::unique_ptr<Encoder> encoder;
std::unique_ptr<llama_model, decltype(&llama_model_free)> model(nullptr, llama_model_free);
std::unique_ptr<llama_context, decltype(&llama_free)> ctx(nullptr, llama_free);
std::unique_ptr<mtmd_context, decltype(&mtmd_free)> vision(nullptr, mtmd_free);
void unload() {
    vision.reset();
    ctx.reset();
    model.reset();
    encoder.reset();
}
std::vector<float> embed(const char* path, std::vector<int64_t> ids) {
    if (!encoder) {
        unload();
        static auto api = runtime();
        auto next = std::make_unique<Encoder>(*api);
        next->load(path);
        encoder = std::move(next);
    }
    return encoder->encode(ids);
}
bool stopped(void* ticket) {
    return generation.load() != *static_cast<int64_t*>(ticket) ||
           (activeReview && cancelledReview.load() >= activeReview);
}
std::string plan(const char* path, const std::string& prompt, const char* grammar, int64_t ticket,
        const std::string& projector = {}, const std::vector<std::string>& images = {},
        std::function<void(const char*, int)> emit = {}, int outputLimit = 512) {
    require(!stopped(&ticket));
    if (!model) {
        unload();
        static const bool initialized = [] {
            llama_log_set([](ggml_log_level, const char*, void*) {}, nullptr);
            llama_backend_init();
            return true;
        }();
        (void)initialized;
        auto options = llama_model_default_params();
        options.n_gpu_layers = 0;
        options.progress_callback = [](float, void* data) { return !stopped(data); };
        options.progress_callback_user_data = &ticket;
        model.reset(llama_model_load_from_file(path, options));
        require(model != nullptr);
    }
    auto vocab = llama_model_get_vocab(model.get());
    if (!ctx) {
        auto config = llama_context_default_params();
        config.n_ctx = 4096;
        config.n_batch = 512;
        config.n_threads = config.n_threads_batch = threads;
        ctx.reset(llama_init_from_model(model.get(), config));
        require(ctx != nullptr);
    }
    // Reuse only allocations. Wipe the KV cache and unregister the stack pointer
    // on every return, including cancellation, truncation and decode errors.
    struct Reset {
        ~Reset() {
            llama_set_abort_callback(ctx.get(), nullptr, nullptr);
            llama_memory_clear(llama_get_memory(ctx.get()), true);
        }
    } reset;
    llama_set_abort_callback(ctx.get(), stopped, &ticket);
    std::unique_ptr<llama_sampler, decltype(&llama_sampler_free)> sampler(
        llama_sampler_chain_init(llama_sampler_chain_default_params()), llama_sampler_free);
    if (grammar) {
        auto constraint = llama_sampler_init_grammar(vocab, grammar, "root");
        require(constraint != nullptr);
        llama_sampler_chain_add(sampler.get(), constraint);
    } else {
        llama_sampler_chain_add(sampler.get(), llama_sampler_init_penalties(64, 1.08f, 0, 0));
    }
    llama_sampler_chain_add(sampler.get(), llama_sampler_init_greedy());
    const int limit = grammar ? 32 : outputLimit;
    llama_pos past = 0;
    if (images.empty()) {
        std::vector<llama_token> tokens(4096 - limit);
        int n = llama_tokenize(vocab, prompt.data(), prompt.size(), tokens.data(), tokens.size(), true, true);
        require(n > 0);
        while (past < n) {
            const int count = std::min(n - past, 512);
            require(!stopped(&ticket) && llama_decode(ctx.get(), llama_batch_get_one(tokens.data()+past, count)) == 0);
            past += count;
        }
    } else {
        auto params = mtmd_context_params_default();
        params.use_gpu = params.warmup = params.print_timings = false;
        params.n_threads = threads;
        params.image_max_tokens = 384;
        vision.reset(mtmd_init_from_file(projector.c_str(), model.get(), params));
        require(vision && mtmd_support_vision(vision.get()));
        std::vector<std::unique_ptr<mtmd_bitmap, decltype(&mtmd_bitmap_free)>> owned;
        std::vector<const mtmd_bitmap*> views;
        for (const auto& bytes : images) {
            require(!stopped(&ticket));
            auto image = mtmd_helper_bitmap_init_from_buf(vision.get(),
                reinterpret_cast<const unsigned char*>(bytes.data()), bytes.size());
            require(image != nullptr);
            owned.emplace_back(image, mtmd_bitmap_free);
            views.push_back(image);
        }
        std::unique_ptr<mtmd_input_chunks, decltype(&mtmd_input_chunks_free)> chunks(
            mtmd_input_chunks_init(), mtmd_input_chunks_free);
        mtmd_input_text text{prompt.c_str(), true, true};
        require(mtmd_tokenize(vision.get(), chunks.get(), &text, views.data(), views.size()) == 0);
        require(mtmd_helper_get_n_tokens(chunks.get()) + limit <= 4096);
        require(!stopped(&ticket) && mtmd_helper_eval_chunks(vision.get(), ctx.get(), chunks.get(),
            0, 0, 512, true, &past) == 0);
        vision.reset();
    }
    std::string result;
    for (int i = 0; i < limit; ++i) {
        require(!stopped(&ticket));
        auto token = llama_sampler_sample(sampler.get(), ctx.get(), -1);
        if (llama_vocab_is_eog(vocab, token)) return result;
        char buf[512];
        int len = llama_token_to_piece(vocab, token, buf, sizeof(buf), 0, false);
        require(len > 0 && len <= 512);
        if (emit) emit(buf, len);
        result.append(buf, len);
        auto batch = llama_batch_get_one(&token, 1);
        batch.pos = &past;
        require(llama_decode(ctx.get(), batch) == 0);
        ++past;
    }
    if (!grammar) return result + "…";
    throw std::runtime_error("truncated");
}
}

#ifdef __ANDROID__
#include <jni.h>
#define JNI_METHOD(method) extern "C" JNIEXPORT method JNICALL
JNI_METHOD(void) Java_com_cchelper_app_LocalNative_cancel(JNIEnv*, jobject, jlong id) {
    auto old = generation.load();
    while (old < id && !generation.compare_exchange_weak(old, id)) {}
}
JNI_METHOD(void) Java_com_cchelper_app_LocalNative_workers(JNIEnv*, jobject, jint n) {
    if ((n == 1 || n == 2 || n == 4) && threads != n) { unload(); threads = n; }
}
JNI_METHOD(void) Java_com_cchelper_app_LocalNative_release(JNIEnv*, jobject) { unload(); }
std::string stringOf(JNIEnv* env, jstring value) {
    auto data = env->GetStringUTFChars(value, nullptr);
    require(data != nullptr);
    std::string result(data);
    env->ReleaseStringUTFChars(value, data);
    return result;
}
JNI_METHOD(jfloatArray) Java_com_cchelper_app_LocalNative_embed(JNIEnv* env, jobject, jstring path, jintArray ids) {
    try {
        std::vector<jint> input(env->GetArrayLength(ids));
        env->GetIntArrayRegion(ids, 0, input.size(), input.data());
        auto vec = embed(stringOf(env, path).c_str(), {input.begin(), input.end()});
        auto out = env->NewFloatArray(vec.size());
        if (out) env->SetFloatArrayRegion(out, 0, vec.size(), vec.data());
        return out;
    } catch (...) { unload(); return nullptr; }
}
static std::string readBytes(JNIEnv* env, jbyteArray bytes) {
    std::string result(env->GetArrayLength(bytes), '\0');
    env->GetByteArrayRegion(bytes, 0, result.size(), reinterpret_cast<jbyte*>(result.data()));
    return result;
}
JNI_METHOD(void) Java_com_cchelper_app_ReviewNative_cancel(JNIEnv*, jobject, jlong ticket) {
    auto old = cancelledReview.load();
    while (old < ticket && !cancelledReview.compare_exchange_weak(old, ticket)) {}
}
JNI_METHOD(jbyteArray) Java_com_cchelper_app_ReviewNative_run(JNIEnv* env, jobject, jstring path,
        jbyteArray prompt, jint limit, jlong id, jlong ticket) {
    struct Reset { ~Reset() { activeReview = 0; } } reset;
    try {
        require(ticket > 0 && limit > 0 && limit <= 256);
        activeReview = ticket;
        auto output = plan(stringOf(env, path).c_str(), readBytes(env, prompt), nullptr, id,
            {}, {}, {}, limit);
        auto bytes = env->NewByteArray(output.size());
        if (bytes) env->SetByteArrayRegion(bytes, 0, output.size(), reinterpret_cast<const jbyte*>(output.data()));
        return bytes;
    } catch (...) { return nullptr; }
}
JNI_METHOD(jbyteArray) Java_com_cchelper_app_LocalNative_chat(JNIEnv* env, jobject self, jstring path,
        jstring projector, jbyteArray prompt, jobjectArray images, jlong id) {
    try {
        auto send = env->GetMethodID(env->GetObjectClass(self), "piece", "([B)V");
        require(send != nullptr);
        auto bytes = [&](const char* data, int size) {
            auto array = env->NewByteArray(size);
            require(array != nullptr);
            env->SetByteArrayRegion(array, 0, size, reinterpret_cast<const jbyte*>(data));
            return array;
        };
        std::vector<std::string> files;
        for (int i = 0; i < env->GetArrayLength(images); ++i) {
            auto file = static_cast<jbyteArray>(env->GetObjectArrayElement(images, i));
            files.push_back(readBytes(env, file));
            env->DeleteLocalRef(file);
        }
        auto output = plan(stringOf(env, path).c_str(), readBytes(env, prompt), nullptr, id,
            stringOf(env, projector), files, [&](const char* buf, int len) {
                auto chunk = bytes(buf, len);
                env->CallVoidMethod(self, send, chunk);
                env->DeleteLocalRef(chunk);
                require(!env->ExceptionCheck());
            });
        return bytes(output.data(), output.size());
    } catch (...) { unload(); return nullptr; }
}
JNI_METHOD(jstring) Java_com_cchelper_app_LocalNative_plan(JNIEnv* env, jobject, jstring path,
        jbyteArray prompt, jstring grammar, jlong id) {
    try {
        std::string input(env->GetArrayLength(prompt), '\0');
        env->GetByteArrayRegion(prompt, 0, input.size(), reinterpret_cast<jbyte*>(input.data()));
        auto result = plan(stringOf(env, path).c_str(), input, stringOf(env, grammar).c_str(), id);
        return env->NewStringUTF(result.c_str());
    } catch (...) {
        if (generation.load() == id) unload();
        return nullptr;
    }
}
#else
#include <iostream>
// Host regression harness. Read synthetic prompts or token ids, never application data.
int main(int argc, char** argv) {
    require(argc == 3);
    if (const auto* value = getenv("CC_THREADS")) {
        threads = atoi(value);
        require(threads == 1 || threads == 2 || threads == 4);
    }
    std::string line;
    while (std::getline(std::cin, line)) {
        if (std::string(argv[2]) == "embed") {
            std::vector<int64_t> ids;
            const char* start = line.c_str();
            char* end;
            while (*start) {
                auto id = strtol(start, &end, 10);
                require(end != start);
                ids.push_back(id);
                start = end;
            }
            auto v = embed(argv[1], ids);
            for (float f : v) std::cout << f << " ";
            std::cout << std::endl;
        } else {
            for (char& ch : line) if (ch == '\t') ch = '\n';
            auto pos = line.find('\x1e');
            std::string grammar = pos == std::string::npos ? argv[2] : line.substr(0, pos);
            if (pos != std::string::npos) line.erase(0, pos + 1);
            std::cout << plan(argv[1], line, grammar.c_str(), 0) << std::endl;
        }
    }
    unload();
}
#endif
