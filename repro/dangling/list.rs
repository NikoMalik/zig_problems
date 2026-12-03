struct Conn {
    fd: i32,
    open: bool,
}

fn main() {
    let mut conns = vec![Conn { fd: 3, open: true }];
    let first = &mut conns[0];
    for i in 0..1000 {
        conns.push(Conn { fd: i + 4, open: true });
    }
    first.open = false;
    println!("conns[0].open = {} fd {}", conns[0].open, conns[0].fd);
}
