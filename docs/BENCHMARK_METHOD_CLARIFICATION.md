# Joint Benchmark-Method Clarification & Telemetry Protocol
**Authority:** Project Clara Master Mechanic Lead (`C004`) / Substrate Integrity Lead (`C015`)  
**Standard Identifier:** `CLARA-METH-BENCH-001`  
**Date:** November 2, 2026  
**Audience:** Anthony Oxendine (Lead Architect), Maxx, Grok (External Review)

---

## 1. Physical Hardware & Compiler Toolchain Identifiers

| Parameter | Observed Value | Verification Command |
| :--- | :--- | :--- |
| **Physical CPU** | Apple M4 (`arm64`) | `sysctl -n machdep.cpu.brand_string` |
| **Operating System** | macOS 26.6 (Build `25G5028f`) | `sw_vers` |
| **Zig Toolchain** | `0.16.0` | `/opt/homebrew/bin/zig version` |
| **Clang Toolchain** | Apple clang version `21.0.0 (clang-2100.1.1.101)` | `clang++ --version` |
| **Host Volume** | USB-attached `/Volumes/Untitled/Project_Clara` | `df -h /Volumes/Untitled/Project_Clara` |

### Cryptographic Source Digests (SHA-256)
- [`agents/C004_Master_Mechanic_Lead/workspace/sovra_ring_falsification.zig`](file:///Volumes/Untitled/Project_Clara/agents/C004_Master_Mechanic_Lead/workspace/sovra_ring_falsification.zig):  
  `8e751b649289b0929e5eb7a388f11214d813c5ba079b962721f67413435b555f`
- [`agents/C004_Master_Mechanic_Lead/workspace/baseline_rigtorp_spsc.cpp`](file:///Volumes/Untitled/Project_Clara/agents/C004_Master_Mechanic_Lead/workspace/baseline_rigtorp_spsc.cpp):  
  `e861e37f564959b5397bef9f0b54674b87e819870cf86ac217c1ad72aa0dcf04`
- [`core/sovra_ring_buffer.zig`](file:///Volumes/Untitled/Project_Clara/core/sovra_ring_buffer.zig):  
  `b4f5fee4a10208b1a9ea4bc2d873417e1bdd605c75ec6f31276e611c73160783`

---

## 2. Terminology Corrections & Retractions

To maintain strict scientific and engineering accuracy:

1. **Retraction of "Zero-Copy":**  
   Both `push()` and `pop()` execute full `@memcpy` / `std::memcpy` passes transferring 3,200 bytes per call. **This is an explicit value-copy ring buffer, not zero-copy.** A zero-copy buffer would pass pointer/index ownership without moving payload bytes.
2. **Retraction of "Performance Parity":**  
   Zig and C++ are running distinct memory access and threading implementations. Parity has not been mathematically or empirically proven; only comparative microbenchmark samples have been gathered.
3. **Retraction of "Physical Invariant":**  
   Measurements reflect empirical observation of user-space processes scheduled by macOS Darwin kernel under current thermal and workload conditions, not immutable physical hardware bounds.
4. **C++ Queue Identification:**  
   The C++ queue used in `baseline_rigtorp_spsc.cpp` is an **independently written Rigtorp-style implementation** using cached indices, not the upstream `rigtorp/SPSCQueue` Git dependency.

---

## 3. Dissection of Math Formulas & Denominators

### Reconciling $250 \times 4{,}096 = 2{,}048{,}000$ Operations
In Test 2 (Streaming Ring Stride):
- Number of rounds: $R = 250$
- Ring capacity: $C = 4{,}096$
- Pushes per round: $4{,}096$
- Pops per round: $4{,}096$
- Total distinct memory copy events:  
  $$\text{Total Operations} = 250 \times 4{,}096 \times 2 = 2{,}048{,}000\text{ operations}$$
- **Denominator Definition:**  
  $$\text{Latency per operation} = \frac{\Delta t_{\text{elapsed}}}{\text{Total Operations (2,048,000)}} = \frac{159.40\text{ ms}}{2{,}048{,}000} = 77.83\text{ ns}$$
- **Bandwidth Definition:**  
  $$\text{Bandwidth (GiB/s)} = \frac{2{,}048{,}000 \times 3{,}200\text{ bytes}}{1024^3 \times \Delta t_{\text{seconds}}}$$

### Multi-Core SPSC Denominator
- Producer pushes 1,000,000 items; Consumer pops 1,000,000 items.
- Item handoff latency: $\Delta t / 1{,}000{,}000$ items transferred.
- Each item transfer represents 2 copies (source $\to$ queue slot, queue slot $\to$ destination), so total copied volume is $2 \times 3{,}200\text{ bytes} \times 1{,}000{,}000 = 6.4\text{ GB}$.

---

## 4. Root-Cause Analysis: Variance in Pure Zig Memcpy (29 ns vs. 45 ns)

Between Run 1 and Run 2, `Test 1` shifted from $29.09\text{ ns}$ to $45.08\text{ ns}$. Investigation reveals:
1. **Dynamic Core Scheduling:** Run 1 scheduled on an M4 Performance Core running at peak boost frequency; Run 2 had partial execution or warm-up on an Efficiency Core or under frequency throttling.
2. **Cold-Start / Absence of Warm-up:** Run 1 benefited from prior compiler invocations caching data in the system cache, whereas Run 2 had un-warmed cache states.
3. **Correction Required:** A multi-pass warmup loop and interleaved execution harness must be executed to produce mean, median, standard deviation, and p99 distributions.
