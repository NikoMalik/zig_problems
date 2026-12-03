#[derive(Clone, Copy)]
struct Pair {
    a: u32,
    b: u32,
}

#[derive(Clone, Copy)]
struct Range {
    lo: u32,
    hi: u32,
}

fn main() {
    let mut p = Pair { a: 1, b: 2 };
    p = Pair { a: p.b, b: p.a };
    println!("struct swap: a={} b={},expected a=2 b=1", p.a, p.b);

    let mut arr = [1u32, 2];
    arr = [arr[1], arr[0]];
    println!("array swap: {} {},expected 2 1", arr[0], arr[1]);

    let mut r = Range { lo: 10, hi: 20 };
    r = Range { lo: r.hi, hi: r.hi + (r.hi - r.lo) };
    println!("window shift: lo={} hi={},expected lo=20 hi=30", r.lo, r.hi);
}
