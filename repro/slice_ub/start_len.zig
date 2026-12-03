const std = @import("std");

fn onlyStart(buf: []u8, start: usize) usize {
    return buf[start..].len;
}

fn startPlusLen(buf: []u8, start: usize, n: usize) usize {
    return buf[start..][0..n].len;
}

fn startEnd(buf: []u8, start: usize, n: usize) usize {
    return buf[start .. start + n].len;
}

pub fn main() void {
    var mem: [16]u8 = @splat(0);
    const buf: []u8 = mem[4..12];
    var start: usize = std.math.maxInt(usize) - 2;
    std.mem.doNotOptimizeAway(&start);
    const which: u8 = 'a';
    switch (which) {
        'a' => std.debug.print("buf[start..][0..5].len = {d}\n", .{startPlusLen(buf, start, 5)}),
        'b' => std.debug.print("buf[start..].len = {d}\n", .{onlyStart(buf, start)}),
        'c' => std.debug.print("buf[start .. start + 5].len = {d}\n", .{startEnd(buf, start, 5)}),
        else => {},
    }
}
