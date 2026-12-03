use std::hint::black_box;
use std::time::Instant;

const BUDGET_NS: u128 = 300_000_000;
const BATCH: u64 = 16;

#[inline(never)]
fn bench<R>(name: &str, mut f: impl FnMut() -> R) {
    let t0 = Instant::now();
    let mut n: u64 = 0;
    loop {
        for _ in 0..BATCH {
            black_box(f());
        }
        n += BATCH;
        let el = t0.elapsed().as_nanos();
        if el >= BUDGET_NS {
            println!("{name} {:.2}", el as f64 / n as f64);
            return;
        }
    }
}

#[inline(never)]
fn noop(x: usize) -> usize {
    x
}

#[inline(never)]
fn parse_u64(s: &[u8]) -> u64 {
    let mut v: u64 = 0;
    let mut i = 0;
    while i < s.len() {
        v = v * 10 + (s[i] - b'0') as u64;
        i += 1;
    }
    v
}

fn itoa(v0: u64, buf: &mut [u8; 20]) -> usize {
    let mut v = v0;
    let mut i = 20;
    loop {
        i -= 1;
        buf[i] = (v % 10) as u8 + b'0';
        v /= 10;
        if v == 0 {
            break;
        }
    }
    20 - i
}

#[inline(never)]
fn itoa_bench(v: u64) -> usize {
    let mut buf = [0u8; 20];
    let n = itoa(v, &mut buf);
    black_box(&buf);
    n
}

#[inline(never)]
fn find_byte(s: &[u8], b: u8) -> usize {
    let mut i = 0;
    while i < s.len() {
        if s[i] == b {
            return i;
        }
        i += 1;
    }
    s.len()
}

#[inline(never)]
fn histogram(s: &[u8], counts: &mut [u32]) -> u32 {
    let mut i = 0;
    while i < counts.len() {
        counts[i] = 0;
        i += 1;
    }
    i = 0;
    while i < s.len() {
        counts[s[i] as usize] += 1;
        i += 1;
    }
    counts[7]
}

fn sift_down(a: &mut [u32], start: usize, end: usize) {
    let mut root = start;
    while root * 2 + 1 < end {
        let mut child = root * 2 + 1;
        if child + 1 < end && a[child] < a[child + 1] {
            child += 1;
        }
        if a[root] >= a[child] {
            return;
        }
        a.swap(root, child);
        root = child;
    }
}

#[inline(never)]
fn heapsort(src: &[u32], a: &mut [u32]) -> u32 {
    let mut i = 0;
    while i < src.len() {
        a[i] = src[i];
        i += 1;
    }
    let mut start = a.len() / 2;
    while start > 0 {
        start -= 1;
        sift_down(a, start, a.len());
    }
    let mut end = a.len();
    while end > 1 {
        end -= 1;
        a.swap(0, end);
        sift_down(a, 0, end);
    }
    a[a.len() / 2]
}

#[inline(never)]
fn matmul(a: &[f32], b: &[f32], c: &mut [f32], n: usize) -> f32 {
    let mut i = 0;
    while i < n {
        let mut j = 0;
        while j < n {
            let mut s = 0.0f32;
            let mut k = 0;
            while k < n {
                s += a[i * n + k] * b[k * n + j];
                k += 1;
            }
            c[i * n + j] = s;
            j += 1;
        }
        i += 1;
    }
    c[n + 1]
}

#[inline(never)]
fn sieve(flags: &mut [bool]) -> usize {
    let mut i = 0;
    while i < flags.len() {
        flags[i] = true;
        i += 1;
    }
    let mut cnt = 0;
    i = 2;
    while i < flags.len() {
        if flags[i] {
            cnt += 1;
            let mut j = i * i;
            while j < flags.len() {
                flags[j] = false;
                j += i;
            }
        }
        i += 1;
    }
    cnt
}

#[inline(never)]
fn alloc_free(n: usize) -> u8 {
    let mut p: Vec<u8> = Vec::with_capacity(n);
    p.spare_capacity_mut()[0].write(1);
    unsafe { p.set_len(1) };
    let r = p[0];
    black_box(p.as_ptr());
    r
}

fn main() {
    let mut x: u32 = 12345;
    let mut text = vec![0u8; 4096];
    for t in text.iter_mut() {
        x = x.wrapping_mul(1103515245).wrapping_add(12345);
        *t = ((x >> 16) % 200) as u8;
    }
    text[4095] = 255;
    let mut src = vec![0u32; 4096];
    for s in src.iter_mut() {
        x = x.wrapping_mul(1103515245).wrapping_add(12345);
        *s = x >> 8;
    }
    let mut ma = vec![0f32; 64 * 64];
    let mut mb = vec![0f32; 64 * 64];
    for (p, q) in ma.iter_mut().zip(mb.iter_mut()) {
        x = x.wrapping_mul(1103515245).wrapping_add(12345);
        *p = (x >> 24) as f32;
        *q = ((x >> 16) & 0xff) as f32;
    }
    let mut counts = vec![0u32; 256];
    let mut dst = vec![0u32; 4096];
    let mut mc = vec![0f32; 64 * 64];
    let mut flags = vec![false; 65536];
    let num = black_box(*b"123456789012");
    let v = black_box(1234567890123u64);

    bench("noop", || noop(black_box(1)));
    bench("parse_u64", || parse_u64(black_box(&num)));
    bench("itoa", || itoa_bench(black_box(v)));
    bench("find_byte_4096", || find_byte(black_box(&text), 255));
    bench("histogram_4096", || histogram(black_box(&text), &mut counts));
    bench("heapsort_4096", || heapsort(black_box(&src), &mut dst));
    bench("matmul_64", || matmul(black_box(&ma), black_box(&mb), &mut mc, black_box(64)));
    bench("sieve_65536", || sieve(&mut flags));
    bench("alloc_64", || alloc_free(black_box(64)));
    bench("alloc_16384", || alloc_free(black_box(16384)));
    bench("alloc_1048576", || alloc_free(black_box(1 << 20)));
}
