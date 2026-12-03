const std = @import("std");

fn name(id: u8) []const u8 {
    var buf: [16]u8 = undefined;
    return std.fmt.bufPrint(&buf, "conn-{d}", .{id}) catch unreachable;
}

fn clobber() u64 {
    var junk: [64]u64 = undefined;
    for (&junk, 0..) |*j, i| j.* = i *% 0x0101010101010101;
    return junk[7];
}

pub fn main() void {
    const n = name(7);
    _ = clobber();
    std.debug.print("name = {s}\n", .{n});
}
