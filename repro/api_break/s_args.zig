const std = @import("std");
pub fn main() !void {
var it = std.process.args(); _ = it.next();
}
