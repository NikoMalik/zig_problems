use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Instant;
fn main() {
    let n = 20000;
    let x = Arc::new(AtomicUsize::new(0));
    let t0 = Instant::now();
    for _ in 0..n {
        let x = x.clone();
        std::thread::spawn(move || { x.fetch_add(1, Ordering::Relaxed); }).join().unwrap();
    }
    println!("{:.0} ns per spawn+join,x={}", t0.elapsed().as_nanos() as f64 / n as f64, x.load(Ordering::Relaxed));
}
