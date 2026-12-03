const std = @import("std");
pub fn main() !void {
const v = std.posix.getenv("HOME"); std.debug.print("{any}\n", .{v});
}
