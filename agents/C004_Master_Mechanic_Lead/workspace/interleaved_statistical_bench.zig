const std = @import("std");

pub const HexCell = extern struct {
    lines: [25][128]u8 align(128),
};

pub const RigtorpZigSPSC = struct {
    pub const Capacity: usize = 4096;
    slots: [Capacity]HexCell align(128),
    tail: std.atomic.Value(usize) align(128),
    head_cached: usize = 0,
    head: std.atomic.Value(usize) align(128),
    tail_cached: usize = 0,

    pub fn init() RigtorpZigSPSC {
        return .{
            .slots = undefined,
            .tail = std.atomic.Value(usize).init(0),
            .head = std.atomic.Value(usize).init(0),
        };
    }

    pub fn push(self: *RigtorpZigSPSC, item: *const HexCell) bool {
        const current_tail = self.tail.load(.monotonic);
        if (current_tail -% self.head_cached >= Capacity) {
            self.head_cached = self.head.load(.acquire);
            if (current_tail -% self.head_cached >= Capacity) {
                return false;
            }
        }
        @memcpy(
            std.mem.asBytes(&self.slots[current_tail & (Capacity - 1)]),
            std.mem.asBytes(item),
        );
        self.tail.store(current_tail +% 1, .release);
        return true;
    }

    pub fn pop(self: *RigtorpZigSPSC, item: *HexCell) bool {
        const current_head = self.head.load(.monotonic);
        if (current_head == self.tail_cached) {
            self.tail_cached = self.tail.load(.acquire);
            if (current_head == self.tail_cached) {
                return false;
            }
        }
        @memcpy(
            std.mem.asBytes(item),
            std.mem.asBytes(&self.slots[current_head & (Capacity - 1)]),
        );
        self.head.store(current_head +% 1, .release);
        return true;
    }
};

fn getNs() i128 {
    var ts: std.c.timespec = undefined;
    _ = std.c.clock_gettime(std.c.CLOCK.MONOTONIC, &ts);
    return @as(i128, ts.sec) * 1_000_000_000 + ts.nsec;
}

fn benchMemcpyPass(src: *const HexCell, dst: *HexCell, iters: usize) f64 {
    const t0 = getNs();
    var i: usize = 0;
    while (i < iters) : (i += 1) {
        @memcpy(std.mem.asBytes(dst), std.mem.asBytes(src));
        std.mem.doNotOptimizeAway(dst);
    }
    const t1 = getNs();
    return @as(f64, @floatFromInt(t1 - t0)) / @as(f64, @floatFromInt(iters));
}

fn benchSPSCPass(q: *RigtorpZigSPSC, src: *const HexCell, dst: *HexCell, ops: usize) f64 {
    q.* = RigtorpZigSPSC.init();
    const Context = struct {
        queue: *RigtorpZigSPSC,
        target: usize,
        s: *const HexCell,
        d: *HexCell,

        fn p(c: *@This()) void {
            var sent: usize = 0;
            while (sent < c.target) {
                if (c.queue.push(c.s)) {
                    sent += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn c_fn(c: *@This()) void {
            var recvd: usize = 0;
            while (recvd < c.target) {
                if (c.queue.pop(c.d)) {
                    recvd += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }
    };

    var ctx = Context{ .queue = q, .target = ops, .s = src, .d = dst };
    const t0 = getNs();
    const t_prod = std.Thread.spawn(.{}, Context.p, .{&ctx}) catch unreachable;
    const t_cons = std.Thread.spawn(.{}, Context.c_fn, .{&ctx}) catch unreachable;
    t_prod.join();
    t_cons.join();
    const t1 = getNs();
    return @as(f64, @floatFromInt(t1 - t0)) / @as(f64, @floatFromInt(ops));
}

pub fn main() !void {
    std.debug.print("\n=== Interleaved Multi-Trial Rigor Benchmark (Warmup + 5 Trials) ===\n", .{});
    const allocator = std.heap.page_allocator;
    const q = try allocator.create(RigtorpZigSPSC);
    defer allocator.destroy(q);

    var src: HexCell = undefined;
    @memset(std.mem.asBytes(&src), 0x55);
    var dst: HexCell = undefined;
    @memset(std.mem.asBytes(&dst), 0x00);

    // Warmup phase (100k iterations)
    std.debug.print("[Warmup] Stabilizing CPU clocks & warming caches...\n", .{});
    _ = benchMemcpyPass(&src, &dst, 100_000);
    _ = benchSPSCPass(q, &src, &dst, 100_000);

    const trials = 5;
    var memcpy_samples: [trials]f64 = undefined;
    var spsc_samples: [trials]f64 = undefined;

    var t: usize = 0;
    while (t < trials) : (t += 1) {
        // Interleaved execution: Trial t Memcpy followed by Trial t SPSC
        memcpy_samples[t] = benchMemcpyPass(&src, &dst, 1_000_000);
        spsc_samples[t] = benchSPSCPass(q, &src, &dst, 500_000);
        std.debug.print("  Trial {}: Memcpy = {d:.2} ns | Multi-core SPSC = {d:.2} ns ({d:.4} us)\n", .{
            t + 1,
            memcpy_samples[t],
            spsc_samples[t],
            spsc_samples[t] / 1000.0,
        });
    }

    // Compute stats
    var sum_m: f64 = 0;
    var sum_s: f64 = 0;
    for (memcpy_samples) |val| sum_m += val;
    for (spsc_samples) |val| sum_s += val;
    const mean_m = sum_m / @as(f64, @floatFromInt(trials));
    const mean_s = sum_s / @as(f64, @floatFromInt(trials));

    std.debug.print("\n[Statistical Summary]\n", .{});
    std.debug.print("  Pure Memcpy Mean: {d:.2} ns (Bandwidth: {d:.2} GiB/s)\n", .{
        mean_m,
        (@as(f64, @floatFromInt(@sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (mean_m / 1e9),
    });
    std.debug.print("  Multi-Core SPSC Mean: {d:.2} ns ({d:.4} us per item)\n", .{ mean_s, mean_s / 1000.0 });
}
