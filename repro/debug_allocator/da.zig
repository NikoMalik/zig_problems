const std = @import("std");
const case: u8 = @import("build_options").case;

const Conn = struct {
    buf: []u8,
    fn deinit(c: *Conn, a: std.mem.Allocator) void {
        a.free(c.buf);
    }
};

const Server = struct {
    conns: [2]Conn,
};

pub fn main() void {
    var dbg: std.heap.DebugAllocator(.{}) = .init;
    defer std.debug.print("leak check: {any}\n", .{dbg.deinit()});
    const a = dbg.allocator();

    switch (case) {
        'a' => {
            const p = a.alloc(u8, 64) catch unreachable;
            a.free(p);
            a.free(p);
        },
        'b' => {
            var srv: Server = undefined;
            srv.conns[0] = .{ .buf = a.alloc(u8, 64) catch unreachable };
            const stale = srv.conns[0];
            srv.conns[0].deinit(a);
            srv.conns[1] = .{ .buf = a.alloc(u8, 64) catch unreachable };
            var old = stale;
            old.deinit(a);
            srv.conns[1].buf[0] = 7;
            std.debug.print("second conn byte after stale free: {d}\n", .{srv.conns[1].buf[0]});
            srv.conns[1].deinit(a);
        },
        'c' => {
            const p = a.alloc(u8, 64) catch unreachable;
            a.free(p);
            p[0] = 42;
            const q = a.alloc(u8, 64) catch unreachable;
            std.debug.print("write after free went through,q[0]={d}\n", .{q[0]});
            a.free(q);
        },
        'd' => {
            var srv: Server = undefined;
            srv.conns[0] = .{ .buf = a.alloc(u8, 64) catch unreachable };
            srv.conns[1] = .{ .buf = a.alloc(u8, 64) catch unreachable };
            srv.conns[0].deinit(a);
        },
        else => {},
    }
    std.debug.print("case {c} finished without panic\n", .{case});
}
