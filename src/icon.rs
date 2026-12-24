// The keycap icon as RGBA pixels, drawn on a 32 x 32 grid.
pub fn rgba(size: usize, on: bool) -> Vec<u8> {
    let inside = |x: f64, y: f64, l: f64, t: f64, w: f64, h: f64, r: f64| {
        let (dx, dy) = ((l + r - x).max(x - (l + w - r)).max(0.0), (t + r - y).max(y - (t + h - r)).max(0.0));
        x >= l && x <= l + w && y >= t && y <= t + h && dx * dx + dy * dy <= r * r
    };
    let (side, top, ink) = if on { ([179, 92, 43], [245, 153, 84], [23, 23, 26]) } else { ([95, 95, 100], [150, 150, 155], [60, 60, 65]) };
    let mut out = Vec::with_capacity(size * size * 4);
    for i in 0..size * size {
        let mut c = [0.0; 4];
        for s in 0..16 {
            let x = ((i % size) as f64 + (s % 4) as f64 / 4.0 + 0.125) * 32.0 / size as f64;
            let y = ((i / size) as f64 + (s / 4) as f64 / 4.0 + 0.125) * 32.0 / size as f64;
            let bar = [(8.6, 5.0), (12.6, 10.6), (16.6, 7.4), (20.6, 3.4)].iter().any(|&(l, h)| inside(x, y, l, 12.8 - h / 2.0, 2.4, h, 1.2));
            let p = if bar { ink } else if inside(x, y, 4.0, 1.5, 24.0, 23.0, 4.5) { top } else if inside(x, y, 1.0, 1.0, 30.0, 30.0, 5.5) { side } else { continue };
            for k in 0..3 { c[k] += p[k] as f64; }
            c[3] += 1.0;
        }
        for k in 0..3 { out.push(if c[3] > 0.0 { (c[k] / c[3]).round() as u8 } else { 0 }); }
        out.push((c[3] / 16.0 * 255.0).round() as u8);
    }
    out
}
