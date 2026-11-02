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
    var stale_wrap_errors: usize = 0;
    var timed_out: bool = false;

    const Context = struct {
        rb: *DartRingBuffer,
        total: usize,
        pushes: *usize,
        pops: *usize,
        mismatches: *usize,
        stale_wraps: *usize,
        timeout: bool = false,

        fn producer(c: *@This()) void {
            var cell: HexCell = undefined;
            var seq: u64 = 0;
            while (seq < c.total and !c.timeout) {
                // Populate all 3,200 bytes using full 64-bit sequence in splitmix64 PRNG
                // This eliminates the 256-wrap periodicity of u8 truncation
                var state: u64 = seq *% 0x9E3779B97F4A7C15 +% 1;
                
                // Pack 64-bit sequence directly into header
                const seq_bytes = std.mem.asBytes(&seq);
                @memcpy(cell.lines[0][0..8], seq_bytes);

                // Fill remaining 3,192 bytes with deterministic pseudo-random stream derived from seq
                var b_idx: usize = 8;
                while (b_idx < 3200) : (b_idx += 8) {
                    state = (state ^ (state >> 30)) *% 0xBF58476D1CE4E5B9;
                    state = (state ^ (state >> 27)) *% 0x94D049BB133111EB;
                    state = state ^ (state >> 31);
                    const chunk = std.mem.asBytes(&state);
                    const line_idx = b_idx / 128;
                    const offset = b_idx % 128;
                    @memcpy(cell.lines[line_idx][offset .. offset + 8], chunk);
                }

                if (c.rb.push(&cell)) {
                    seq += 1;
                    c.pushes.* = seq;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn consumer(c: *@This()) void {
            var cell: HexCell = undefined;
            var expected_seq: u64 = 0;
            while (expected_seq < c.total and !c.timeout) {
                if (c.rb.pop(&cell)) {
                    // 1. Check strict 64-bit sequence order
                    var received_seq: u64 = undefined;
                    @memcpy(std.mem.asBytes(&received_seq), cell.lines[0][0..8]);

                    if (received_seq != expected_seq) {
                        c.stale_wraps.* += 1;
                    }

                    // 2. Re-derive exact PRNG stream for expected_seq and verify all 3,192 bytes
                    var state: u64 = received_seq *% 0x9E3779B97F4A7C15 +% 1;
                    var b_idx: usize = 8;
                    while (b_idx < 3200) : (b_idx += 8) {
                        state = (state ^ (state >> 30)) *% 0xBF58476D1CE4E5B9;
                        state = (state ^ (state >> 27)) *% 0x94D049BB133111EB;
                        state = state ^ (state >> 31);
                        const expected_chunk = std.mem.asBytes(&state);
                        const line_idx = b_idx / 128;
                        const offset = b_idx % 128;
                        if (!std.mem.eql(u8, cell.lines[line_idx][offset .. offset + 8], expected_chunk)) {
                            c.mismatches.* += 1;
                        }
                    }

                    expected_seq += 1;
                    c.pops.* = expected_seq;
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
        .stale_wraps = &stale_wrap_errors,
    };

    const t_start = getNs();
    const t_prod = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const t_cons = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});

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

    std.debug.print("\n=== UNBOUNDED 64-BIT SEQUENCE + FULL 3,200-BYTE PRNG VERIFICATION ===\n", .{});
    std.debug.print("  Target Operations: {}\n", .{target_ops});
    std.debug.print("  Completed Pushes: {}\n", .{completed_pushes});
    std.debug.print("  Completed Pops: {}\n", .{completed_pops});
    std.debug.print("  Stale / Misplaced Item Errors: {}\n", .{stale_wrap_errors});
    std.debug.print("  Corrupted Payload Bytes / Chunks: {}\n", .{byte_mismatches});
    std.debug.print("  Timed Out: {}\n", .{timed_out});
    std.debug.print("  Elapsed Time: {d:.2} ms\n", .{@as(f64, @floatFromInt(t_elapsed)) / 1_000_000.0});
}
