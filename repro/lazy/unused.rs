#![allow(dead_code)]

fn close_all(conns: &[i32]) {
    let total: u32 = "not a number";
    println!("closed {}", total + conns.len());
}

pub fn parse(s: &str) -> u32 {
    s.parse::<u32>()
}

fn main() {
    println!("built and ran");
}
