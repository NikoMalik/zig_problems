const std = @import("std");

fn foo(buf: []u8, start: usize, n: usize) void {
    const dst = buf[start..][0..n];
    for (dst) |*elem| {
        elem.* = 4;
    }
}

pub fn main() void {
    var mem: [16]u8 = @splat(0);
    const buf: []u8 = mem[4..12];
    const start: usize = std.math.maxInt(usize) - 2;
    foo(buf, start, 5);
    std.debug.print("no panic, mem = {any}\n", .{mem});
}
