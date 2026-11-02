#include <iostream>
#include <vector>
#include <thread>
#include <atomic>
#include <chrono>
#include <cstring>
#include <cstdint>

// 3200-byte cell aligned to 128 bytes
struct alignas(128) HexCell {
    uint8_t data[3200];
};

// Standard Rigtorp-style SPSC queue with cache-line padded indices
template <typename T, size_t Capacity>
class RigtorpSPSCQueue {
    static_assert((Capacity & (Capacity - 1)) == 0, "Capacity must be power of 2");

    alignas(128) T slots[Capacity];

    alignas(128) std::atomic<size_t> tail{0};
    size_t head_cached{0};

    alignas(128) std::atomic<size_t> head{0};
    size_t tail_cached{0};

public:
    bool push(const T& item) {
        size_t current_tail = tail.load(std::memory_order_relaxed);
        if (current_tail - head_cached >= Capacity) {
            head_cached = head.load(std::memory_order_acquire);
            if (current_tail - head_cached >= Capacity) {
                return false;
            }
        }
        std::memcpy(&slots[current_tail & (Capacity - 1)], &item, sizeof(T));
        tail.store(current_tail + 1, std::memory_order_release);
        return true;
    }

    bool pop(T& item) {
        size_t current_head = head.load(std::memory_order_relaxed);
        if (current_head == tail_cached) {
            tail_cached = tail.load(std::memory_order_acquire);
            if (current_head == tail_cached) {
                return false;
            }
        }
        std::memcpy(&item, &slots[current_head & (Capacity - 1)], sizeof(T));
        head.store(current_head + 1, std::memory_order_release);
        return true;
    }
};

int main() {
    std::cout << "\n=== C++ Clang -O3 Baseline: Plain memcpy & Rigtorp SPSC ===\n";

    HexCell src;
    HexCell dst;
    std::memset(src.data, 0x5A, sizeof(src.data));
    std::memset(dst.data, 0x00, sizeof(dst.data));

    // 1. Plain C memcpy baseline (with assembly barrier to prevent DCE)
    const size_t l1_iters = 1000000;
    auto t0 = std::chrono::high_resolution_clock::now();
    for (size_t i = 0; i < l1_iters; ++i) {
        std::memcpy(dst.data, src.data, sizeof(dst.data));
        asm volatile("" : : "r"(dst.data) : "memory");
    }
    auto t1 = std::chrono::high_resolution_clock::now();
    double l1_ns = std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count() / (double)l1_iters;
    double l1_gib = (sizeof(HexCell) * (double)l1_iters / (1024.0 * 1024.0 * 1024.0)) / 
                    (std::chrono::duration_cast<std::chrono::duration<double>>(t1 - t0).count());

    std::cout << "[Baseline 1: C++ Clang -O3 Plain memcpy 3200B]\n";
    std::cout << "  Per-copy: " << l1_ns << " ns | Bandwidth: " << l1_gib << " GiB/s\n\n";

    // 2. Rigtorp-style SPSC Multi-Core Queue
    auto* queue = new RigtorpSPSCQueue<HexCell, 4096>();
    const size_t spsc_ops = 1000000;

    auto start = std::chrono::high_resolution_clock::now();
    std::thread producer([&]() {
        HexCell local_src;
        std::memset(local_src.data, 0x77, sizeof(local_src.data));
        for (size_t i = 0; i < spsc_ops; ++i) {
            local_src.data[0] = static_cast<uint8_t>(i & 0xFF);
            while (!queue->push(local_src)) {
                #if defined(__aarch64__)
                asm volatile("yield");
                #endif
            }
        }
    });

    std::thread consumer([&]() {
        HexCell local_dst;
        for (size_t i = 0; i < spsc_ops; ++i) {
            while (!queue->pop(local_dst)) {
                #if defined(__aarch64__)
                asm volatile("yield");
                #endif
            }
            asm volatile("" : : "r"(local_dst.data) : "memory");
        }
    });

    producer.join();
    consumer.join();
    auto end = std::chrono::high_resolution_clock::now();

    double spsc_total_ms = std::chrono::duration_cast<std::chrono::duration<double, std::milli>>(end - start).count();
    double spsc_ns_per_item = std::chrono::duration_cast<std::chrono::nanoseconds>(end - start).count() / (double)spsc_ops;
    double spsc_gib = (sizeof(HexCell) * 2.0 * (double)spsc_ops / (1024.0 * 1024.0 * 1024.0)) / 
                      (std::chrono::duration_cast<std::chrono::duration<double>>(end - start).count());

    std::cout << "[Baseline 2: Rigtorp SPSC Multi-Core Queue (Clang -O3)]\n";
    std::cout << "  Total Elapsed: " << spsc_total_ms << " ms for 1M round-trip handoffs\n";
    std::cout << "  End-to-End Latency per item: " << spsc_ns_per_item << " ns (" << spsc_ns_per_item / 1000.0 << " us)\n";
    std::cout << "  Effective Pipeline Bandwidth: " << spsc_gib << " GiB/s\n";

    delete queue;
    return 0;
}
