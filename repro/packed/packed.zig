const std = @import("std");

const P = packed struct(u32) {
    a: u2,
    b: u3,
    c: u7,
    d: u1,
    e: u19,
};

const Q = packed struct(u16) {
    x: u2,
    y: i5,
    z: u9,
};

const Small = struct {
    a: u2,
    b: u3,
    c: bool,
    d: u1,
};

fn ref(a: u2, b: u3, c: u7, d: u1, e: u19) u32 {
    return @as(u32, a) | @as(u32, b) << 2 | @as(u32, c) << 5 | @as(u32, d) << 12 | @as(u32, e) << 13;
}

fn setB(p: *align(4:2:4) u3, v: u3) void {
    p.* = v;
}

var fails: u32 = 0;

fn check(name: []const u8, i: usize, got: anytype, want: @TypeOf(got)) void {
    if (got != want) {
        if (fails < 12) std.debug.print("FAIL {s} iter {d}: got {any} want {any}\n", .{ name, i, got, want });
        fails += 1;
    }
}

pub fn main() void {
    var rng = std.Random.DefaultPrng.init(42);
    const r = rng.random();
    var arr: [64]P = undefined;
    var arr2: [64]u2 = undefined;
    var vec: @Vector(16, u2) = @splat(0);
    var smalls: [32]Small = undefined;

    for (0..200_000) |i| {
        const a = r.int(u2);
        const b = r.int(u3);
        const c = r.int(u7);
        const d = r.int(u1);
        const e = r.int(u19);

        var p: P = @bitCast(r.int(u32));
        p.a = a;
        p.b = b;
        p.c = c;
        p.d = d;
        p.e = e;
        check("field write", i, @as(u32, @bitCast(p)), ref(a, b, c, d, e));

        const k = r.uintLessThan(usize, arr.len);
        arr[k] = p;
        arr[k].b +%= 1;
        check("array elem field +%=", i, @as(u32, @bitCast(arr[k])), ref(a, b +% 1, c, d, e));

        setB(&arr[k].b, b);
        check("bit pointer write", i, @as(u32, @bitCast(arr[k])), ref(a, b, c, d, e));

        const p2: P = .{ .a = a, .b = b, .c = c, .d = d, .e = e };
        check("packed ==", i, p2 == p, true);

        var q: Q = .{ .x = a, .y = @bitCast(b +% @as(u5, @truncate(c >> 2))), .z = @truncate(e) };
        q.y -%= 3;
        const wy: i5 = @as(i5, @bitCast(b +% @as(u5, @truncate(c >> 2)))) -% 3;
        check("signed field", i, @as(u16, @bitCast(q)), @as(u16, a) | @as(u16, @as(u5, @bitCast(wy))) << 2 | @as(u16, @as(u9, @truncate(e))) << 7);

        const j = r.uintLessThan(usize, arr2.len);
        arr2[j] = a;
        arr2[j] +%= b2(b);
        check("u2 array", i, arr2[j], a +% b2(b));

        const vi = r.int(u4);
        var tmp: [16]u2 = vec;
        tmp[vi] = a;
        vec = @as(@Vector(16, u2), tmp) +% @as(@Vector(16, u2), @splat(1));
        const back: [16]u2 = vec;
        check("u2 vector", i, back[vi], a +% 1);

        const si = r.uintLessThan(usize, smalls.len);
        smalls[si] = .{ .a = a, .b = b, .c = d == 1, .d = d };
        const copy = smalls[si];
        check("struct with u2 copy", i, @as(u32, copy.a) | @as(u32, copy.b) << 2 | @as(u32, @intFromBool(copy.c)) << 5 | @as(u32, copy.d) << 6, @as(u32, a) | @as(u32, b) << 2 | @as(u32, d) << 5 | @as(u32, d) << 6);

        const opt: ?u2 = if (d == 1) a else null;
        check("optional u2", i, if (opt) |o| @as(u3, o) else 7, if (d == 1) @as(u3, a) else 7);
    }
    std.debug.print("fails: {d}\n", .{fails});
}

fn b2(b: u3) u2 {
    return @truncate(b);
}
