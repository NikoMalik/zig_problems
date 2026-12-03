use bumpalo::Bump;
use std::hint::black_box;
use std::time::Instant;

const NODES: usize = 1000;
const ROUNDS: usize = 20_000;

struct Node<'a> {
    next: Option<&'a Node<'a>>,
    id: u64,
    data: [u64; 6],
}

fn build_list(a: &Bump, n: usize) -> u64 {
    let mut head: Option<&Node> = None;
    for i in 0..n {
        let i = i as u64;
        head = Some(a.alloc(Node { next: head, id: i, data: [i; 6] }));
    }
    let mut sum = 0u64;
    let mut it = head;
    while let Some(node) = it {
        sum = sum.wrapping_add(node.id).wrapping_add(node.data[5]);
        it = node.next;
    }
    sum
}

fn build_slices(a: &Bump, n: usize) -> u64 {
    let mut sum = 0u64;
    for i in 0..n {
        let s = a.alloc_slice_fill_with(4 + i % 13, |j| j as u32);
        sum = sum.wrapping_add(u64::from(s[s.len() - 1]));
    }
    sum
}

fn run(name: &str, f: fn(&Bump, usize) -> u64) {
    let mut bump = Bump::new();
    let mut best = f64::MAX;
    for _ in 0..3 {
        let mut r = 0u64;
        let t0 = Instant::now();
        for _ in 0..ROUNDS {
            r = r.wrapping_add(f(&bump, black_box(NODES)));
            bump.reset();
        }
        black_box(r);
        best = best.min(t0.elapsed().as_nanos() as f64 / (ROUNDS * NODES) as f64);
    }
    println!("{name} {best:.2}");
}

fn main() {
    run("list_64b", build_list);
    run("slices", build_slices);
}
