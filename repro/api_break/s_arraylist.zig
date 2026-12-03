const std = @import("std");
pub fn main() !void {
var l: std.ArrayList(u8) = .empty; defer l.deinit(std.heap.page_allocator); try l.append(std.heap.page_allocator, 1);
}
