const std = @import("std");

/// 3,200-byte HexCell payload: exactly 25 cache lines of 128 bytes each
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

/// DART Circular Ring Buffer of 4,096 entries (12.5 MB working footprint)
pub const DartRingBuffer = struct {
    pub const Capacity: usize = 4096;

    cells: [Capacity]HexCell align(128),
    head: std.atomic.Value(usize),
    tail: std.atomic.Value(usize),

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
    std.debug.print("\n[+] SOVRA DSL Memory Stride Optimization (Nodes: C004 / C015)\n", .{});
    std.debug.print("    HexCell Size: {} bytes (25 x 128B cache lines)\n", .{@sizeOf(HexCell)});
    std.debug.print("    DART Ring Buffer Size: {} entries ({d:.2} MB)\n", .{
        DartRingBuffer.Capacity,
        @as(f64, @floatFromInt(DartRingBuffer.Capacity * @sizeOf(HexCell))) / (1024.0 * 1024.0),
    });

    const allocator = std.heap.page_allocator;
    const ring = try allocator.create(DartRingBuffer);
    defer allocator.destroy(ring);
    ring.* = DartRingBuffer.init();

    const cell_src = HexCell.initPattern(0xA5);
    var cell_dst = HexCell.initPattern(0x00);

    const iterations: usize = 1_000_000;
    std.debug.print("    Executing {} push/pop pipeline cycles...\n", .{iterations});

    const t_start = getNs();

    var i: usize = 0;
    while (i < iterations) : (i += 1) {
        _ = ring.push(&cell_src);
        _ = ring.pop(&cell_dst);
    }

    const t_end = getNs();
    const elapsed_ns = t_end - t_start;
    const total_transfers = iterations * 2;
    const ns_per_transfer = @as(f64, @floatFromInt(elapsed_ns)) / @as(f64, @floatFromInt(total_transfers));
    const us_per_transfer = ns_per_transfer / 1000.0;
    const throughput_gbps = (@as(f64, @floatFromInt(total_transfers * @sizeOf(HexCell))) / (1024.0 * 1024.0 * 1024.0)) / (@as(f64, @floatFromInt(elapsed_ns)) / 1_000_000_000.0);

    std.debug.print("    Total Elapsed Time: {d:.2} ms\n", .{@as(f64, @floatFromInt(elapsed_ns)) / 1_000_000.0});
    std.debug.print("    Latency Per Transfer: {d:.4} us (Target: < 0.50 us)\n", .{us_per_transfer});
    std.debug.print("    Memory Bandwidth: {d:.2} GB/s\n", .{throughput_gbps});

    if (us_per_transfer < 0.50) {
        std.debug.print("    [RECEIPT: VERIFIED] Memory transfer latency strictly below 0.50 us threshold.\n", .{});
    } else {
        std.debug.print("    [RECEIPT: FAILED] Latency target missed.\n", .{});
    }
}
