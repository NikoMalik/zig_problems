const std = @import("std");
const linux = std.os.linux;

const gpa = std.heap.c_allocator;
const budget_ns: i64 = 300_000_000;
const batch = 16;

fn now() i64 {
    var ts: linux.timespec = undefined;
    _ = linux.clock_gettime(.MONOTONIC, &ts);
    return @as(i64, ts.sec) * 1_000_000_000 + ts.nsec;
}

fn bench(name: []const u8, comptime f: anytype, args: anytype) void {
    const t0 = now();
    var t1 = t0;
    var n: u64 = 0;
    while (t1 - t0 < budget_ns) {
        for (0..batch) |_| {
            var a = args;
            asm volatile (""
                :
                : [p] "r" (&a),
                : .{ .memory = true });
            const r = @call(.never_inline, f, a);
            std.mem.doNotOptimizeAway(r);
        }
        n += batch;
        t1 = now();
    }
    std.debug.print("{s} {d:.2}\n", .{ name, @as(f64, @floatFromInt(t1 - t0)) / @as(f64, @floatFromInt(n)) });
}

fn rt(comptime T: type, x: T) T {
    var y = x;
    asm volatile (""
        :
        : [p] "r" (&y),
        : .{ .memory = true });
    return y;
}

fn noop(x: usize) usize {
    return x;
}

fn parseU64(s: []const u8) u64 {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        v = v * 10 + (s[i] - '0');
    }
    return v;
}

fn itoa(v0: u64, buf: *[20]u8) usize {
    var v = v0;
    var i: usize = 20;
    while (true) {
        i -= 1;
        buf[i] = @intCast(v % 10 + '0');
        v /= 10;
        if (v == 0) break;
    }
    return 20 - i;
}

fn itoaBench(v: u64) usize {
    var buf: [20]u8 = undefined;
    const n = itoa(v, &buf);
    std.mem.doNotOptimizeAway(&buf);
    return n;
}

fn findByte(s: []const u8, b: u8) usize {
    var i: usize = 0;
    while (i < s.len) : (i += 1) {
        if (s[i] == b) return i;
    }
    return s.len;
}

fn histogram(s: []const u8, counts: []u32) u32 {
    var i: usize = 0;
    while (i < counts.len) : (i += 1) counts[i] = 0;
    i = 0;
    while (i < s.len) : (i += 1) counts[s[i]] += 1;
    return counts[7];
}

fn siftDown(a: []u32, start: usize, end: usize) void {
    var root = start;
    while (root * 2 + 1 < end) {
        var child = root * 2 + 1;
        if (child + 1 < end and a[child] < a[child + 1]) child += 1;
        if (a[root] >= a[child]) return;
        const t = a[root];
        a[root] = a[child];
        a[child] = t;
        root = child;
    }
}

fn heapsort(src: []const u32, a: []u32) u32 {
    var i: usize = 0;
    while (i < src.len) : (i += 1) a[i] = src[i];
    var start = a.len / 2;
    while (start > 0) {
        start -= 1;
        siftDown(a, start, a.len);
    }
    var end = a.len;
    while (end > 1) {
        end -= 1;
        const t = a[0];
        a[0] = a[end];
        a[end] = t;
        siftDown(a, 0, end);
    }
    return a[a.len / 2];
}

fn matmul(a: []const f32, b: []const f32, c: []f32, n: usize) f32 {
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var j: usize = 0;
        while (j < n) : (j += 1) {
            var s: f32 = 0;
            var k: usize = 0;
            while (k < n) : (k += 1) s += a[i * n + k] * b[k * n + j];
            c[i * n + j] = s;
        }
    }
    return c[n + 1];
}

fn sieve(flags: []bool) usize {
    var i: usize = 0;
    while (i < flags.len) : (i += 1) flags[i] = true;
    var cnt: usize = 0;
    i = 2;
    while (i < flags.len) : (i += 1) {
        if (flags[i]) {
            cnt += 1;
            var j = i * i;
            while (j < flags.len) : (j += i) flags[j] = false;
        }
    }
    return cnt;
}

fn allocFree(n: usize) u8 {
    const p = gpa.alloc(u8, n) catch @panic("oom");
    p[0] = 1;
    const r = p[0];
    std.mem.doNotOptimizeAway(p.ptr);
    gpa.free(p);
    return r;
}

var g_text: [4096]u8 = undefined;
var g_counts: [256]u32 = undefined;
var g_src: [4096]u32 = undefined;
var g_dst: [4096]u32 = undefined;
var g_ma: [64 * 64]f32 = undefined;
var g_mb: [64 * 64]f32 = undefined;
var g_mc: [64 * 64]f32 = undefined;
var g_flags: [65536]bool = undefined;

pub fn main() void {
    var x: u32 = 12345;
    for (&g_text) |*t| {
        x = x *% 1103515245 +% 12345;
        t.* = @truncate((x >> 16) % 200);
    }
    g_text[4095] = 255;
    for (&g_src) |*s| {
        x = x *% 1103515245 +% 12345;
        s.* = x >> 8;
    }
    for (&g_ma, &g_mb) |*p, *q| {
        x = x *% 1103515245 +% 12345;
        p.* = @floatFromInt(x >> 24);
        q.* = @floatFromInt((x >> 16) & 0xff);
    }
    var num = "123456789012".*;
    std.mem.doNotOptimizeAway(&num);
    var v: u64 = 1234567890123;
    std.mem.doNotOptimizeAway(&v);

    bench("noop", noop, .{rt(usize, 1)});
    bench("parse_u64", parseU64, .{rt([]const u8, &num)});
    bench("itoa", itoaBench, .{rt(u64, v)});
    bench("find_byte_4096", findByte, .{ rt([]const u8, &g_text), @as(u8, 255) });
    bench("histogram_4096", histogram, .{ rt([]const u8, &g_text), rt([]u32, &g_counts) });
    bench("heapsort_4096", heapsort, .{ rt([]const u32, &g_src), rt([]u32, &g_dst) });
    bench("matmul_64", matmul, .{ rt([]const f32, &g_ma), rt([]const f32, &g_mb), rt([]f32, &g_mc), rt(usize, 64) });
    bench("sieve_65536", sieve, .{rt([]bool, &g_flags)});
    bench("alloc_64", allocFree, .{rt(usize, 64)});
    bench("alloc_16384", allocFree, .{rt(usize, 16384)});
    bench("alloc_1048576", allocFree, .{rt(usize, 1 << 20)});
}
