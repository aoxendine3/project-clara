const std = @import("std");

/// 3,200-byte HexCell payload: 25 cache lines of 128 bytes each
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
/// Features 128-byte cache-line isolation on head and tail pointers
/// to eliminate false sharing under cross-core multi-threaded operation.
pub const DartRingBuffer = struct {
    pub const Capacity: usize = 4096;

    cells: [Capacity]HexCell align(128),
    head: std.atomic.Value(usize) align(128),
    tail: std.atomic.Value(usize) align(128),

    pub fn init() DartRingBuffer {
        return .{
            .cells = undefined,
            .head = std.atomic.Value(usize).init(0),
            .tail = std.atomic.Value(usize).init(0),
        };
    }

    /// Single-Producer push with acquire/release memory semantics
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

    /// Single-Consumer pop with acquire/release memory semantics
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
