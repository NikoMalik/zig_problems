const std = @import("std");
const linux = std.os.linux;
const Allocator = std.mem.Allocator;

const nodes = 1000;
const rounds = 20_000;

const Node = struct {
    next: ?*Node,
    id: u64,
    data: [6]u64,
};

fn now() i64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(i64, ts.sec) * 1_000_000_000 + ts.nsec;
}

fn hide(comptime T: type, x: T) T {
    return asm volatile (""
        : [ret] "=r" (-> T),
        : [x] "0" (x),
    );
}

fn hideAlloc(a: Allocator) Allocator {
    return .{ .ptr = hide(*anyopaque, a.ptr), .vtable = hide(*const Allocator.VTable, a.vtable) };
}

fn buildList(a: Allocator, n: usize) u64 {
    var head: ?*Node = null;
    for (0..n) |i| {
        const node = a.create(Node) catch @panic("oom");
        node.* = .{ .next = head, .id = i, .data = @splat(i) };
        head = node;
    }
    var sum: u64 = 0;
    var it = head;
    while (it) |node| : (it = node.next) sum +%= node.id +% node.data[5];
    return sum;
}

fn buildSlices(a: Allocator, n: usize) u64 {
    var sum: u64 = 0;
    for (0..n) |i| {
        const s = a.alloc(u32, 4 + i % 13) catch @panic("oom");
        for (s, 0..) |*x, j| x.* = @intCast(j);
        sum +%= s[s.len - 1];
    }
    return sum;
}

fn run(name: []const u8, comptime f: fn (Allocator, usize) u64) void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    var best: f64 = std.math.floatMax(f64);
    for (0..3) |_| {
        var r: u64 = 0;
        const t0 = now();
        for (0..rounds) |_| {
            r +%= f(hideAlloc(arena.allocator()), hide(usize, nodes));
            _ = arena.reset(.retain_capacity);
        }
        std.mem.doNotOptimizeAway(r);
        best = @min(best, @as(f64, @floatFromInt(now() - t0)) / (rounds * nodes));
    }
    std.debug.print("{s} {d:.2}\n", .{ name, best });
}

var fba_buf: [1 << 20]u8 = undefined;

fn runFba(name: []const u8, comptime f: fn (Allocator, usize) u64, comptime through_vtable: bool) void {
    var fba = std.heap.FixedBufferAllocator.init(&fba_buf);
    var best: f64 = std.math.floatMax(f64);
    for (0..3) |_| {
        var r: u64 = 0;
        const t0 = now();
        for (0..rounds) |_| {
            const a = if (through_vtable) hideAlloc(fba.allocator()) else fba.allocator();
            r +%= f(a, hide(usize, nodes));
            fba.reset();
        }
        std.mem.doNotOptimizeAway(r);
        best = @min(best, @as(f64, @floatFromInt(now() - t0)) / (rounds * nodes));
    }
    std.debug.print("{s} {d:.2}\n", .{ name, best });
}

pub fn main() void {
    run("arena_vtable_list_64b", buildList);
    run("arena_vtable_slices", buildSlices);
    runFba("fba_vtable_list_64b", buildList, true);
    runFba("fba_vtable_slices", buildSlices, true);
    runFba("fba_inlined_list_64b", buildList, false);
    runFba("fba_inlined_slices", buildSlices, false);
}
