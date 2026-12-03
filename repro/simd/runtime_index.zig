const V16 = @Vector(16, u8);

export fn lookup(table: *const [16]u8, idx: *const [16]u8, out: *[16]u8) void {
    const t: V16 = table.*;
    const i: V16 = idx.* & @as(V16, @splat(0x0f));
    var r: V16 = undefined;
    inline for (0..16) |k| r[k] = t[i[k]];
    out.* = r;
}

export fn sad(a: *const [16]u8, b: *const [16]u8) u64 {
    const x: V16 = a.*;
    const y: V16 = b.*;
    const d = @max(x, y) - @min(x, y);
    const w: @Vector(16, u16) = d;
    return @reduce(.Add, w);
}

export fn maddubs(a: *const [16]u8, b: *const [16]i8, out: *[8]i16) void {
    const x: @Vector(16, i16) = @as(V16, a.*);
    const y: @Vector(16, i16) = @as(@Vector(16, i8), b.*);
    const p = x *% y;
    const ev = @shuffle(i16, p, undefined, [8]i32{ 0, 2, 4, 6, 8, 10, 12, 14 });
    const od = @shuffle(i16, p, undefined, [8]i32{ 1, 3, 5, 7, 9, 11, 13, 15 });
    out.* = ev +| od;
}
