const std = @import("std");

pub const HexCell = extern struct {
    lines: [25][128]u8 align(128),
};

pub const RigtorpZigSPSC = struct {
    pub const Capacity: usize = 4096;
    comptime {
        std.debug.assert((Capacity & (Capacity - 1)) == 0);
    }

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

pub fn main() !void {
    const allocator = std.heap.page_allocator;
    const q = try allocator.create(RigtorpZigSPSC);
    defer allocator.destroy(q);
    q.* = RigtorpZigSPSC.init();

    var cell_src: HexCell = undefined;
    @memset(std.mem.asBytes(&cell_src), 0xAA);
    var cell_dst: HexCell = undefined;
    @memset(std.mem.asBytes(&cell_dst), 0x00);

    const Context = struct {
        queue: *RigtorpZigSPSC,
        ops: usize,
        src: *const HexCell,
        dst: *HexCell,

        fn producer(ctx: *@This()) void {
            var sent: usize = 0;
            while (sent < ctx.ops) {
                if (ctx.queue.push(ctx.src)) {
                    sent += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn consumer(ctx: *@This()) void {
            var recvd: usize = 0;
            while (recvd < ctx.ops) {
                if (ctx.queue.pop(ctx.dst)) {
                    recvd += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }
    };

    const spsc_ops: usize = 1_000_000;
    var ctx = Context{
        .queue = q,
        .ops = spsc_ops,
        .src = &cell_src,
        .dst = &cell_dst,
    };

    const t0 = getNs();
    const prod = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const cons = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});
    prod.join();
    cons.join();
    const t1 = getNs();

    const elapsed_ns = t1 - t0;
    const ns_per_item = @as(f64, @floatFromInt(elapsed_ns)) / @as(f64, @floatFromInt(spsc_ops));
    const gib = (@as(f64, @floatFromInt(spsc_ops * 2 * @sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (@as(f64, @floatFromInt(elapsed_ns)) / 1_000_000_000.0);

    std.debug.print("\n[Zig 0.16 -O ReleaseFast: Cached-Index Rigtorp SPSC Pattern]\n", .{});
    std.debug.print("  Total Elapsed: {d:.2} ms for 1M handoffs\n", .{@as(f64, @floatFromInt(elapsed_ns)) / 1_000_000.0});
    std.debug.print("  End-to-End Latency per item: {d:.2} ns ({d:.4} us)\n", .{ ns_per_item, ns_per_item / 1000.0 });
    std.debug.print("  Effective Pipeline Bandwidth: {d:.2} GiB/s\n", .{gib});
}
