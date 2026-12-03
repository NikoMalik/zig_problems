use std::thread;

struct Stats {
    requests: u64,
}

fn worker(s: &mut Stats) {
    for _ in 0..1_000_000 {
        s.requests += 1;
    }
}

fn main() {
    let mut stats = Stats { requests: 0 };
    thread::scope(|sc| {
        for _ in 0..4 {
            sc.spawn(|| worker(&mut stats));
        }
    });
    println!("requests = {},expected 4000000", stats.requests);
}
