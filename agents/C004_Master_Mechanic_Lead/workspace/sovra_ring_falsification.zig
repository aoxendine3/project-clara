const std = @import("std");

pub const HexCell = extern struct {
    lines: [25][128]u8 align(128),

    pub fn initPattern(val: u8) HexCell {
        var cell: HexCell = undefined;
        for (&cell.lines) |*line| {
            @memset(line, val);
        }
        return cell;
    }
};

comptime {
    std.debug.assert(@sizeOf(HexCell) == 3200);
    std.debug.assert(@alignOf(HexCell) == 128);
}

pub const DartRingBuffer = struct {
    pub const Capacity: usize = 4096;

    cells: [Capacity]HexCell align(128),
    // Pad head and tail to distinct 128-byte cache lines to eliminate false sharing
    head: std.atomic.Value(usize) align(128),
    tail: std.atomic.Value(usize) align(128),

    pub fn init() DartRingBuffer {
        return .{
            .cells = undefined,
            .head = std.atomic.Value(usize).init(0),
            .tail = std.atomic.Value(usize).init(0),
        };
    }

    pub fn push(self: *DartRingBuffer, source: *const HexCell) bool {
        const current_tail = self.tail.load(.monotonic);
        const current_head = self.head.load(.acquire);

        if (current_tail -% current_head >= Capacity) {
            return false;
        }

        const idx = current_tail % Capacity;
        @memcpy(
            std.mem.asBytes(&self.cells[idx]),
            std.mem.asBytes(source),
        );

        self.tail.store(current_tail +% 1, .release);
        return true;
    }

    pub fn pop(self: *DartRingBuffer, destination: *HexCell) bool {
        const current_head = self.head.load(.monotonic);
        const current_tail = self.tail.load(.acquire);

        if (current_head == current_tail) {
            return false;
        }

        const idx = current_head % Capacity;
        @memcpy(
            std.mem.asBytes(destination),
            std.mem.asBytes(&self.cells[idx]),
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

pub fn main() !void {
    std.debug.print("\n=== SOVRA Ring Falsification Gauntlet (Clara <-> Grok) ===\n", .{});
    const allocator = std.heap.page_allocator;
    const ring = try allocator.create(DartRingBuffer);
    defer allocator.destroy(ring);
    ring.* = DartRingBuffer.init();

    var cell_src = HexCell.initPattern(0xA5);
    var cell_dst = HexCell.initPattern(0x00);

    // ----------------------------------------------------
    // TEST 1: Pure 3200B @memcpy (No atomics, no indexing, hot L1)
    // ----------------------------------------------------
    const iters_l1: usize = 1_000_000;
    var t0 = getNs();
    var i: usize = 0;
    while (i < iters_l1) : (i += 1) {
        @memcpy(std.mem.asBytes(&cell_dst), std.mem.asBytes(&cell_src));
        // Prevent dead-code elimination
        std.mem.doNotOptimizeAway(&cell_dst);
    }
    var t1 = getNs();
    const l1_elapsed_ns = t1 - t0;
    const l1_ns_per_copy = @as(f64, @floatFromInt(l1_elapsed_ns)) / @as(f64, @floatFromInt(iters_l1));
    const l1_gbps = (@as(f64, @floatFromInt(iters_l1 * @sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (@as(f64, @floatFromInt(l1_elapsed_ns)) / 1_000_000_000.0);

    std.debug.print("[Test 1: Pure L1 Memcpy 3200B]\n", .{});
    std.debug.print("  Per-copy: {d:.2} ns | Bandwidth: {d:.2} GiB/s\n\n", .{ l1_ns_per_copy, l1_gbps });

    // ----------------------------------------------------
    // TEST 2: Full Ring Stride (Forced Out of L1/L2 into DRAM)
    // Fill all 4096 slots (12.5 MB), then pop all 4096 slots
    // ----------------------------------------------------
    const rounds: usize = 250; // 250 * 4096 = 1,024,000 push + 1,024,000 pop
    const total_ops: usize = rounds * DartRingBuffer.Capacity * 2;
    t0 = getNs();

    var r: usize = 0;
    while (r < rounds) : (r += 1) {
        var k: usize = 0;
        while (k < DartRingBuffer.Capacity) : (k += 1) {
            _ = ring.push(&cell_src);
        }
        k = 0;
        while (k < DartRingBuffer.Capacity) : (k += 1) {
            _ = ring.pop(&cell_dst);
        }
    }
    t1 = getNs();
    const dram_elapsed_ns = t1 - t0;
    const dram_ns_per_op = @as(f64, @floatFromInt(dram_elapsed_ns)) / @as(f64, @floatFromInt(total_ops));
    const dram_gbps = (@as(f64, @floatFromInt(total_ops * @sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (@as(f64, @floatFromInt(dram_elapsed_ns)) / 1_000_000_000.0);

    std.debug.print("[Test 2: Full 12.5 MB Ring Stride (DRAM / System Cache Streaming)]\n", .{});
    std.debug.print("  Cycles: {} full ring rotations ({} total 3200B transfers)\n", .{ rounds, total_ops });
    std.debug.print("  Total Elapsed: {d:.2} ms\n", .{@as(f64, @floatFromInt(dram_elapsed_ns)) / 1_000_000.0});
    std.debug.print("  Per-op Latency: {d:.2} ns ({d:.4} us)\n", .{ dram_ns_per_op, dram_ns_per_op / 1000.0 });
    std.debug.print("  Streaming Bandwidth: {d:.2} GiB/s\n\n", .{dram_gbps});

    // ----------------------------------------------------
    // TEST 3: Multi-Core SPSC False-Sharing Proof (Threaded Producer/Consumer)
    // ----------------------------------------------------
    const Context = struct {
        rb: *DartRingBuffer,
        target_ops: usize,
        src: *const HexCell,
        dst: *HexCell,

        fn producer(ctx: *@This()) void {
            var sent: usize = 0;
            while (sent < ctx.target_ops) {
                if (ctx.rb.push(ctx.src)) {
                    sent += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn consumer(ctx: *@This()) void {
            var recvd: usize = 0;
            while (recvd < ctx.target_ops) {
                if (ctx.rb.pop(ctx.dst)) {
                    recvd += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }
    };

    const spsc_ops: usize = 1_000_000;
    var ctx = Context{
        .rb = ring,
        .target_ops = spsc_ops,
        .src = &cell_src,
        .dst = &cell_dst,
    };

    t0 = getNs();
    const prod_thread = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const cons_thread = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});

    prod_thread.join();
    cons_thread.join();
    t1 = getNs();

    const spsc_elapsed_ns = t1 - t0;
    const spsc_ns_per_cycle = @as(f64, @floatFromInt(spsc_elapsed_ns)) / @as(f64, @floatFromInt(spsc_ops));
    const spsc_gbps = (@as(f64, @floatFromInt(spsc_ops * 2 * @sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (@as(f64, @floatFromInt(spsc_elapsed_ns)) / 1_000_000_000.0);

    std.debug.print("[Test 3: True Multi-Core SPSC Concurrency (Cross-Core Atomics + Transfer)]\n", .{});
    std.debug.print("  Total Pipeline Elapsed: {d:.2} ms for 1M round trips\n", .{@as(f64, @floatFromInt(spsc_elapsed_ns)) / 1_000_000.0});
    std.debug.print("  End-to-End Latency per item: {d:.2} ns ({d:.4} us)\n", .{ spsc_ns_per_cycle, spsc_ns_per_cycle / 1000.0 });
    std.debug.print("  Effective Pipeline Bandwidth: {d:.2} GiB/s\n", .{spsc_gbps});
}
