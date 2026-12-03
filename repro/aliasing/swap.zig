const std = @import("std");

const Pair = struct { a: u32, b: u32 };

const Range = struct { lo: u32, hi: u32 };

pub fn main() void {
    var p: Pair = .{ .a = 1, .b = 2 };
    p = .{ .a = p.b, .b = p.a };
    std.debug.print("struct swap: a={d} b={d},expected a=2 b=1\n", .{ p.a, p.b });

    var arr: [2]u32 = .{ 1, 2 };
    arr = .{ arr[1], arr[0] };
    std.debug.print("array swap: {d} {d},expected 2 1\n", .{ arr[0], arr[1] });

    var r: Range = .{ .lo = 10, .hi = 20 };
    r = .{ .lo = r.hi, .hi = r.hi + (r.hi - r.lo) };
    std.debug.print("window shift: lo={d} hi={d},expected lo=20 hi=30\n", .{ r.lo, r.hi });
}
