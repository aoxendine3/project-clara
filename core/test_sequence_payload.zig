const std = @import("std");
const sovra = @import("sovra_ring_buffer.zig");
const HexCell = sovra.HexCell;
const DartRingBuffer = sovra.DartRingBuffer;

pub fn main() !void {
    const allocator = std.heap.page_allocator;
    const ring = try allocator.create(DartRingBuffer);
    defer allocator.destroy(ring);
    ring.* = DartRingBuffer.init();

    const ops: usize = 100_000;
    var corrupted_count: usize = 0;

    const Context = struct {
        rb: *DartRingBuffer,
        total: usize,
        corrupted: *usize,

        fn producer(c: *@This()) void {
            var cell = HexCell.initPattern(0);
            var i: usize = 0;
            while (i < c.total) {
                // Write sequence-dependent counter into the payload
                const seq_bytes = std.mem.asBytes(&i);
                @memcpy(cell.lines[0][0..@sizeOf(usize)], seq_bytes);
                cell.lines[24][127] = @truncate(i);

                if (c.rb.push(&cell)) {
                    i += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }

        fn consumer(c: *@This()) void {
            var cell = HexCell.initPattern(0);
            var expected_seq: usize = 0;
            while (expected_seq < c.total) {
                if (c.rb.pop(&cell)) {
                    var received_seq: usize = undefined;
                    const seq_bytes = std.mem.asBytes(&received_seq);
                    @memcpy(seq_bytes, cell.lines[0][0..@sizeOf(usize)]);

                    const last_byte: u8 = cell.lines[24][127];
                    const expected_last: u8 = @truncate(expected_seq);

                    if (received_seq != expected_seq or last_byte != expected_last) {
                        c.corrupted.* += 1;
                    }
                    expected_seq += 1;
                } else {
                    std.atomic.spinLoopHint();
                }
            }
        }
    };

    var ctx = Context{
        .rb = ring,
        .total = ops,
        .corrupted = &corrupted_count,
    };

    const t_prod = try std.Thread.spawn(.{}, Context.producer, .{&ctx});
    const t_cons = try std.Thread.spawn(.{}, Context.consumer, .{&ctx});
    t_prod.join();
    t_cons.join();

    std.debug.print("SEQUENCE_INTEGRITY_CHECK: total={} corrupted={}\n", .{ ops, corrupted_count });
}
