// Single caller, default stream. A failure ends the experiment.
#include <cuda_runtime.h>
#include <chrono>
#include <cstdio>
#include "kernels.cuh"

#define CUDA(call) do { \
    cudaError_t err = (call); \
    if (err != cudaSuccess) { \
        fprintf(stderr, "%s: %s\n", #call, cudaGetErrorString(err)); \
        return 1; \
    } \
} while (0)

static word *a, *b, *result;
static size_t capacity;
static cudaEvent_t start_event, stop_event;
constexpr unsigned threads = 256;

extern "C" int prepare(size_t n) {
    if (!n || n > 100000000 || capacity) return 1;
    cudaDeviceProp prop;
    CUDA(cudaGetDeviceProperties(&prop, 0));
    printf("GPU %s, sm_%d%d, warp %d\n", prop.name, prop.major, prop.minor, prop.warpSize);
    fflush(stdout);
    if (prop.warpSize != 32) return 1;
    CUDA(cudaMalloc(&a, n * sizeof(word)));
    CUDA(cudaMalloc(&b, n * sizeof(word)));
    CUDA(cudaMalloc(&result, (n + threads) * sizeof(word)));
    CUDA(cudaEventCreate(&start_event));
    CUDA(cudaEventCreate(&stop_event));
    capacity = n;
    return 0;
}

extern "C" int measure(int op, size_t n, const word *x, const word *y, word *out, double *ms) {
    if (n > capacity || op < 0 || op > 2) return 1;
    if (n == 0) {
        ms[0] = ms[1] = 0;
        return 0;
    }
    const unsigned blocks = (n + threads - 1) / threads;
    const size_t bytes = n * sizeof(word);
    // Check the tail even when a short map reuses a much larger allocation.
    word guard[threads];
    // Match the host marker so a skipped store cannot reuse the last answer.
    CUDA(cudaMemset(result, 0xaa, bytes));
    CUDA(cudaMemset(result + n, 0xff, sizeof guard));
    CUDA(cudaDeviceSynchronize());
    using Clock = std::chrono::steady_clock;
    const auto begin = Clock::now();
    CUDA(cudaMemcpy(a, x, bytes, cudaMemcpyHostToDevice));
    if (op != 2) CUDA(cudaMemcpy(b, y, bytes, cudaMemcpyHostToDevice));
    CUDA(cudaEventRecord(start_event));
    switch (op) {
        case 0: map_gcds<<<blocks, threads>>>(a, b, result, n); break;
        case 1: map_power<<<blocks, threads>>>(a, b, result, n); break;
        case 2: map_pairs<<<blocks, threads>>>(a, result, n); break;
    }
    CUDA(cudaGetLastError());
    CUDA(cudaEventRecord(stop_event));
    CUDA(cudaMemcpy(out, result, bytes, cudaMemcpyDeviceToHost));
    CUDA(cudaDeviceSynchronize());
    ms[1] = std::chrono::duration<double, std::milli>(Clock::now() - begin).count();
    float elapsed;
    CUDA(cudaEventElapsedTime(&elapsed, start_event, stop_event));
    ms[0] = elapsed;
    CUDA(cudaMemcpy(guard, result + n, sizeof guard, cudaMemcpyDeviceToHost));
    for (auto v : guard) if (v != UINT64_MAX) {
        fprintf(stderr, "output guard overwritten\n");
        return 1;
    }
    return 0;
}

extern "C" int release_buffers() {
    CUDA(cudaEventDestroy(start_event));
    CUDA(cudaEventDestroy(stop_event));
    CUDA(cudaFree(a));
    CUDA(cudaFree(b));
    CUDA(cudaFree(result));
    capacity = 0;
    return 0;
}
