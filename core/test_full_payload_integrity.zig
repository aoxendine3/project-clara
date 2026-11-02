const std = @import("std");
const sovra = @import("sovra_ring_buffer.zig");
const HexCell = sovra.HexCell;
const DartRingBuffer = sovra.DartRingBuffer;

fn getNs() i128 {
    var ts: std.c.timespec = undefined;
    _ = std.c.clock_gettime(std.c.CLOCK.MONOTONIC, &ts);
    return @as(i128, ts.sec) * 1_000_000_000 + ts.nsec;
}

pub fn main() !void {
    const allocator = std.heap.page_allocator;
    const ring = try allocator.create(DartRingBuffer);
    defer allocator.destroy(ring);
    ring.* = DartRingBuffer.init();

    const target_ops: usize = 50_000;
    const timeout_ns: i128 = 10_000_000_000; // 10s watchdog

    var completed_pushes: usize = 0;
    var completed_pops: usize = 0;
    var byte_mismatches: usize = 0;
    var timed_out: bool = false;

    const Context = struct {
        rb: *DartRingBuffer,
        total: usize,
        pushes: *usize,
        pops: *usize,
        mismatches: *usize,
        timeout: bool = false,

        fn producer(c: *@This()) void {
            var cell: HexCell = undefined;
            var i: usize = 0;
            while (i < c.total and !c.timeout) {
                // Populate all 3,200 bytes with a deterministic, sequence-dependent pattern
                const seq_u8: u8 = @truncate(i);
                for (&cell.lines, 0..) |*line, line_idx| {
                    for (line, 0..) |*b, b_idx| {
                        b.* = seq_u8 ^ @as(u8, @truncate(line_idx * 13 + b_idx * 7));
                    }
                }

                if (c.rb.push(&cell)) {
                    i += 1;
                    c.pushes.* = i;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn consumer(c: *@This()) void {
            var cell: HexCell = undefined;
            var expected_i: usize = 0;
            while (expected_i < c.total and !c.timeout) {
                if (c.rb.pop(&cell)) {
                    const expected_seq_u8: u8 = @truncate(expected_i);
                    // Verify all 3,200 bytes match byte-for-byte
                    for (&cell.lines, 0..) |*line, line_idx| {
                        for (line, 0..) |b, b_idx| {
                            const expected_byte = expected_seq_u8 ^ @as(u8, @truncate(line_idx * 13 + b_idx * 7));
                            if (b != expected_byte) {
                                c.mismatches.* += 1;
                            }
                        }
                    }
                    expected_i += 1;
                    c.pops.* = expected_i;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }
    };

    var ctx = Context{
        .rb = ring,
        .total = target_ops,
        .pushes = &completed_pushes,
        .pops = &completed_pops,
        .mismatches = &byte_mismatches,
    };

    const t_start = getNs();
    const t_prod = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const t_cons = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});

    // Watchdog loop
    while (completed_pops < target_ops) {
        if (getNs() - t_start > timeout_ns) {
            ctx.timeout = true;
            timed_out = true;
            break;
        }
        std.Thread.yield() catch {};
    }

    t_prod.join();
    t_cons.join();

    const t_elapsed = getNs() - t_start;

    std.debug.print("\n=== FULL 3,200-BYTE VERIFICATION TELEMETRY ===\n", .{});
    std.debug.print("  Target Operations: {}\n", .{target_ops});
    std.debug.print("  Completed Pushes: {}\n", .{completed_pushes});
    std.debug.print("  Completed Pops: {}\n", .{completed_pops});
    std.debug.print("  Total Bytes Checked: {} ({} MB)\n", .{
        completed_pops * @sizeOf(HexCell),
        (completed_pops * @sizeOf(HexCell)) / (1024 * 1024),
    });
    std.debug.print("  Byte Mismatches: {}\n", .{byte_mismatches});
    std.debug.print("  Timed Out: {}\n", .{timed_out});
    std.debug.print("  Elapsed Time: {d:.2} ms\n", .{@as(f64, @floatFromInt(t_elapsed)) / 1_000_000.0});
}
