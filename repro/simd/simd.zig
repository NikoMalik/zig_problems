const V16 = @Vector(16, u8);

export fn lookup(table: *const [16]u8, idx: *const [16]u8, out: *[16]u8) void {
    for (out, idx) |*o, i| o.* = table[i & 0x0f];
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
