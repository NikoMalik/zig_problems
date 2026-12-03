const std = @import("std");

const Msg = packed struct {
    f0: u8,
    f1: u16,
    f2: u16,
    f3: u8,
};

pub fn main() void {
    const m: Msg = .{ .f0 = 0x30, .f1 = 0, .f2 = 0, .f3 = 0 };
    std.debug.print("f0={x} f1={x} f2={x} f3={x},expected 30 0000 0000 00\n", .{
        std.mem.asBytes(&m.f0),
        std.mem.asBytes(&m.f1),
        std.mem.asBytes(&m.f2),
        std.mem.asBytes(&m.f3),
    });
}
