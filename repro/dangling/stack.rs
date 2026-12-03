fn name(id: u8) -> &'static str {
    let s = format!("conn-{id}");
    &s
}

fn main() {
    println!("name = {}", name(7));
}
