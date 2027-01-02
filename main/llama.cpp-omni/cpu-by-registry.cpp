// cpu-by-registry.cpp: the four functions of ggml's CPU part that the fork calls
// by name, each asked of ggml's registry, as llama.cpp's own programs do. The
// CPU part is a file loaded at the start, one of seven, so no name of it can be
// linked. Hidden: that file has the same names, and must go on finding its own.
#include "ggml-backend.h"
#include "ggml.h"

#define HERE __attribute__((visibility("hidden")))

extern "C" {
HERE bool ggml_backend_is_cpu(ggml_backend_t backend);
HERE void ggml_backend_cpu_set_n_threads(ggml_backend_t backend, int n_threads);
HERE struct ggml_threadpool * ggml_threadpool_new(struct ggml_threadpool_params * params);
HERE void ggml_threadpool_free(struct ggml_threadpool * pool);
}

static void * ask(const char * name) {
    static ggml_backend_reg_t reg = ggml_backend_dev_backend_reg(ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU));
    void * f = ggml_backend_reg_get_proc_address(reg, name);
    GGML_ASSERT(f && "ggml's CPU part lacks a function");
    return f;
}

bool ggml_backend_is_cpu(ggml_backend_t backend) {
    ggml_backend_dev_t dev = backend ? ggml_backend_get_device(backend) : nullptr;
    return dev && ggml_backend_dev_type(dev) == GGML_BACKEND_DEVICE_TYPE_CPU;
}

void ggml_backend_cpu_set_n_threads(ggml_backend_t backend, int n_threads) {
    ((ggml_backend_set_n_threads_t) ask("ggml_backend_set_n_threads"))(backend, n_threads);
}

struct ggml_threadpool * ggml_threadpool_new(struct ggml_threadpool_params * params) {
    return ((struct ggml_threadpool * (*)(struct ggml_threadpool_params *)) ask("ggml_threadpool_new"))(params);
}

void ggml_threadpool_free(struct ggml_threadpool * pool) {
    ((void (*)(struct ggml_threadpool *)) ask("ggml_threadpool_free"))(pool);
}
