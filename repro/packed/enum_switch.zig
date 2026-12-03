const std = @import("std");

const Color = enum(u1) { red, black };

const T = packed struct { a: Color };

const Big = packed struct {
    small: T,

    inline fn case(a: Color) Big {
        return .{ .small = .{ .a = a } };
    }
};

pub fn main() void {
    const tmp: Big = .case(.red);
    const s = switch (tmp) {
        .case(.red) => "red",
        .case(.black) => "black",
    };
    std.debug.print("{s},expected red\n", .{s});
}
