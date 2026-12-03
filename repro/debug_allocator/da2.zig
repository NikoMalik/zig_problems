const std = @import("std");
const case: u8 = @import("build_options").case;

const Conn = struct {
    buf: []u8,
    fn deinit(c: *Conn, a: std.mem.Allocator) void {
        a.free(c.buf);
    }
};

pub fn main() void {
    var dbg: std.heap.DebugAllocator(.{}) = .init;
    defer std.debug.print("leak check: {any}\n", .{dbg.deinit()});
    const a = dbg.allocator();

    var live: [100][]u8 = undefined;
    for (&live) |*l| l.* = a.alloc(u8, 64) catch unreachable;
    defer for (live) |l| a.free(l);

    switch (case) {
        'e' => {
            const p = a.alloc(u8, 64) catch unreachable;
            a.free(p);
            a.free(p);
        },
        'f' => {
            var c1: Conn = .{ .buf = a.alloc(u8, 64) catch unreachable };
            const stale = c1;
            c1.deinit(a);
            var c2: Conn = .{ .buf = a.alloc(u8, 64) catch unreachable };
            std.debug.print("c1 buf {*},c2 buf {*}\n", .{ stale.buf.ptr, c2.buf.ptr });
            var old = stale;
            old.deinit(a);
            c2.buf[0] = 7;
            std.debug.print("c2 still used after stale free,byte {d}\n", .{c2.buf[0]});
            c2.deinit(a);
        },
        'g' => {
            const p = a.alloc(u8, 64) catch unreachable;
            a.free(p);
            p[0] = 42;
            std.debug.print("write after free went through\n", .{});
        },
        else => {},
    }
    std.debug.print("case {c} finished without panic\n", .{case});
}
