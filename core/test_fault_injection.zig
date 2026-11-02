const std = @import("std");
const sovra = @import("sovra_ring_buffer.zig");
const HexCell = sovra.HexCell;
const DartRingBuffer = sovra.DartRingBuffer;

fn getNs() i128 {
    var ts: std.c.timespec = undefined;
    _ = std.c.clock_gettime(std.c.CLOCK.MONOTONIC, &ts);
    return @as(i128, ts.sec) * 1_000_000_000 + ts.nsec;
}

pub const FaultMode = enum {
    none,
    corrupt_header,
    corrupt_body,
    force_timeout,
};

fn runVerificationWithFault(mode: FaultMode) !void {
    const allocator = std.heap.page_allocator;
    const ring = try allocator.create(DartRingBuffer);
    defer allocator.destroy(ring);
    ring.* = DartRingBuffer.init();

    const target_ops: usize = 10_000;
    const timeout_ns: i128 = if (mode == .force_timeout) 50_000_000 else 5_000_000_000; // 50ms for timeout, 5s normal

    var completed_pushes: usize = 0;
    var completed_pops: usize = 0;
    var byte_mismatches: usize = 0;
    var seq_mismatches: usize = 0;
    var timed_out: bool = false;

    const Context = struct {
        rb: *DartRingBuffer,
        total: usize,
        pushes: *usize,
        pops: *usize,
        mismatches: *usize,
        seq_errors: *usize,
        fault: FaultMode,
        abort: bool = false,

        fn producer(c: *@This()) void {
            var cell: HexCell = undefined;
            var seq: u64 = 0;

            if (c.fault == .force_timeout) {
                while (!c.abort) {
                    std.atomic.spinLoopHint();
                }
                return;
            }

            while (seq < c.total and !c.abort) {
                var state: u64 = seq *% 0x9E3779B97F4A7C15 +% 1;
                
                var header_val = seq;
                if (c.fault == .corrupt_header and seq == 500) {
                    header_val = 999999;
                }
                const seq_bytes = std.mem.asBytes(&header_val);
                @memcpy(cell.lines[0][0..8], seq_bytes);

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

                if (c.fault == .corrupt_body and seq == 500) {
                    cell.lines[5][10] ^= 0xFF;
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
            while (expected_seq < c.total and !c.abort) {
                if (c.rb.pop(&cell)) {
                    var received_seq: u64 = undefined;
                    @memcpy(std.mem.asBytes(&received_seq), cell.lines[0][0..8]);

                    if (received_seq != expected_seq) {
                        c.seq_errors.* += 1;
                    }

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
        .seq_errors = &seq_mismatches,
        .fault = mode,
    };

    const t_start = getNs();
    const t_prod = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const t_cons = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});

    while (completed_pops < target_ops) {
        if (getNs() - t_start > timeout_ns) {
            ctx.abort = true;
            timed_out = true;
            break;
        }
        std.Thread.yield() catch {};
    }

    t_prod.join();
    t_cons.join();

    std.debug.print("FAULT_TEST [mode={s}]: pushes={} pops={} seq_errors={} byte_mismatches={} timed_out={}\n", .{
        @tagName(mode),
        completed_pushes,
        completed_pops,
        seq_mismatches,
        byte_mismatches,
        timed_out,
    });

    if (seq_mismatches > 0 or byte_mismatches > 0 or timed_out) {
        std.c.exit(1);
    }
}

pub fn main(init: std.process.Init) !void {
    const raw_args = init.minimal.args.vector;
    var mode = FaultMode.none;
    if (raw_args.len > 1) {
        const arg = std.mem.span(raw_args[1]);
        if (std.mem.eql(u8, arg, "corrupt_header")) mode = .corrupt_header;
        if (std.mem.eql(u8, arg, "corrupt_body")) mode = .corrupt_body;
        if (std.mem.eql(u8, arg, "force_timeout")) mode = .force_timeout;
    }

    try runVerificationWithFault(mode);
}
