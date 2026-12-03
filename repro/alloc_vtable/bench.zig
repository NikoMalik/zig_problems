const std = @import("std");
const linux = std.os.linux;
const Allocator = std.mem.Allocator;

const iters = 20_000_000;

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

inline fn allocFree(a: Allocator, n: usize) u8 {
    const p = a.alloc(u8, n) catch @panic("oom");
    p[0] = 1;
    const r = p[0];
    std.mem.doNotOptimizeAway(p.ptr);
    a.free(p);
    return r;
}

fn noop(n: usize) u8 {
    return @truncate(n);
}

var g_c: Allocator = undefined;
var g_smp: Allocator = undefined;

fn hideAlloc(a: Allocator) Allocator {
    return .{ .ptr = hide(*anyopaque, a.ptr), .vtable = hide(*const Allocator.VTable, a.vtable) };
}

fn cVtable(n: usize) u8 {
    return allocFree(hideAlloc(g_c), n);
}

fn smpVtable(n: usize) u8 {
    return allocFree(hideAlloc(g_smp), n);
}

fn run(name: []const u8, size: usize, comptime f: fn (usize) u8) void {
    var best: f64 = std.math.floatMax(f64);
    for (0..3) |_| {
        const t0 = now();
        var r: u8 = 0;
        for (0..iters) |_| r +%= @call(.never_inline, f, .{hide(usize, size)});
        std.mem.doNotOptimizeAway(r);
        best = @min(best, @as(f64, @floatFromInt(now() - t0)) / iters);
    }
    std.debug.print("{s}_{d} {d:.2}\n", .{ name, size, best });
}

pub fn main() void {
    g_c = std.heap.c_allocator;
    g_smp = std.heap.smp_allocator;
    for ([_]usize{ 64, 16384 }) |size| {
        run("noop", size, noop);
        run("zig_c_vtable", size, cVtable);
        run("zig_smp_vtable", size, smpVtable);
    }
}
