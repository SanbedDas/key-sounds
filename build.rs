// Gives the Windows program its icon.
#[cfg(windows)]
#[path = "src/icon.rs"]
mod icon;

#[cfg(windows)]
fn main() {
    println!("cargo:rerun-if-changed=src/icon.rs");
    let sizes = [16usize, 24, 32, 48, 64, 128, 256];
    let (mut head, mut body) = (vec![0, 0, 1, 0, sizes.len() as u8, 0], vec![]);
    for n in sizes {
        let (px, mask) = (icon::rgba(n, true), n.div_ceil(32) * 4 * n);
        let at = 6 + 16 * sizes.len() + body.len();
        let b = n as u8;   // 256 wraps to 0, which means 256 in this format
        head.extend([b, b, 0, 0, 1, 0, 32, 0]);
        head.extend(((40 + px.len() + mask) as u32).to_le_bytes());
        head.extend((at as u32).to_le_bytes());
        for v in [40, n as u32, 2 * n as u32, 1 | 32 << 16, 0, 0, 0, 0, 0, 0] { body.extend(v.to_le_bytes()); }
        for row in px.chunks(n * 4).rev() { for p in row.chunks(4) { body.extend([p[2], p[1], p[0], p[3]]); } }
        body.extend(vec![0; mask]);
    }
    head.extend(body);
    let f = format!("{}/key-sounds.ico", std::env::var("OUT_DIR").unwrap());
    std::fs::write(&f, head).unwrap();
    winresource::WindowsResource::new().set_icon(&f).set("ProductName", "Key Sounds").set("FileDescription", "Key Sounds").compile().unwrap();
}
#[cfg(not(windows))]
fn main() {}
