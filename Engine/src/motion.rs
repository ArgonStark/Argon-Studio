//! Deterministic, seekable scenes for local previews and silent exports.
//! Straight-alpha RGBA, no windowing, assets, fonts or codecs required.
use std::f32::consts::{PI, TAU};

#[derive(Clone, Copy, Debug)]
struct Color(f32, f32, f32);
impl Color {
    fn mix(self, b: Self, t: f32) -> Self {
        let s = t.clamp(0.0, 1.0);
        Self(
            self.0 + (b.0 - self.0) * s,
            self.1 + (b.1 - self.1) * s,
            self.2 + (b.2 - self.2) * s,
        )
    }
    fn light(self, t: f32) -> Self {
        Self(self.0 * t, self.1 * t, self.2 * t)
    }
}
const WHITE: Color = Color(255., 255., 255.);
const BLACK: Color = Color(0., 0., 0.);

fn ease(t: f32) -> f32 {
    let t = t.clamp(0., 1.);
    t * t * (3. - 2. * t)
}
fn rand(n: u32) -> f32 {
    let a = n.wrapping_mul(747796405).wrapping_add(2891336453);
    let b = ((a >> ((a >> 28) + 4)) ^ a).wrapping_mul(277803737);
    ((b >> 22) ^ b) as f32 / u32::MAX as f32
}

struct Canvas<'a> {
    width: usize,
    height: usize,
    out: &'a mut [u8],
    w: f32,
    h: f32,
    s: f32,
    cx: f32,
    cy: f32,
}
impl Canvas<'_> {
    #[inline]
    fn blend(&mut self, x: usize, y: usize, col: Color, amount: f32) {
        if amount <= 0. || x >= self.width || y >= self.height {
            return;
        }
        let i = 4 * (x + self.width * y);
        let p = &mut self.out[i..i + 4];
        if amount >= 0.999 {
            p.copy_from_slice(&[col.0 as u8, col.1 as u8, col.2 as u8, 255]);
        } else {
            let a = amount + (p[3] as f32 / 255.) * (1. - amount);
            let t = amount / a;
            for (j, c) in [col.0, col.1, col.2].into_iter().enumerate() {
                p[j] = (p[j] as f32 + (c - p[j] as f32) * t + 0.5) as u8;
            }
            p[3] = (a * 255. + 0.5) as u8;
        }
    }
    fn background(&mut self, a: Color, b: Color, tx: f32, ty: f32) {
        let w = self.w;
        let h = self.h;
        for (y, row) in self.out.chunks_exact_mut(4 * self.width).enumerate() {
            let dy = y as f32 / h - ty;
            for (x, rgba) in row.chunks_exact_mut(4).enumerate() {
                let dx = x as f32 / w - tx;
                let v = (1. - (dx * dx + dy * dy) * 1.3).max(0.);
                let c = a.mix(b, v * v);
                rgba.copy_from_slice(&[c.0 as u8, c.1 as u8, c.2 as u8, 255]);
            }
        }
    }
    fn rect(&mut self, x: f32, y: f32, w: f32, h: f32, c: Color, alpha: f32) {
        let end_x = ((x + w).ceil() as usize).min(self.width);
        let end_y = ((y + h).ceil() as usize).min(self.height);
        for py in y.max(0.) as usize..end_y {
            for px in x.max(0.) as usize..end_x {
                self.blend(px, py, c, alpha)
            }
        }
    }
    fn circle(&mut self, cx: f32, cy: f32, r: f32, c: Color, a: f32) {
        if r <= 0. {
            return;
        }
        self.ellipse(cx, cy, r, r, c, a);
    }
    fn ellipse(&mut self, cx: f32, cy: f32, rx: f32, ry: f32, c: Color, a: f32) {
        if rx < 0.01 || ry < 0.01 {
            return;
        }
        let top = ((cy - ry - 1.).floor() as usize).min(self.height);
        let bottom = ((cy + ry + 1.).ceil() as usize).min(self.height);
        for y in top..bottom {
            let d = (y as f32 + 0.5 - cy) / ry;
            let half = (1. - d * d).max(0.).sqrt() * rx;
            let l = cx - half;
            let right = cx + half;
            for x in l.floor() as usize..(right.ceil() as usize).min(self.width) {
                let coverage = 1. - (l - x as f32).max(0.) - (x as f32 + 1. - right).max(0.);
                self.blend(x, y, c, coverage * a);
            }
        }
    }
    fn glow(&mut self, cx: f32, cy: f32, rx: f32, ry: f32, c: Color, a: f32) {
        for y in (cy - ry) as usize..((cy + ry + 1.) as usize).min(self.height) {
            let dy = (y as f32 - cy) / ry;
            for x in (cx - rx) as usize..((cx + rx + 1.) as usize).min(self.width) {
                let dx = (x as f32 - cx) / rx;
                let k = (1. - dx * dx - dy * dy).max(0.);
                self.blend(x, y, c, k * k * k * a)
            }
        }
    }
    fn line(&mut self, from: (f32, f32), to: (f32, f32), r: f32, c: Color, alpha: f32) {
        // Bounding spans following the dominant direction keep long diagonals O(length).
        let (dx, dy) = (to.0 - from.0, to.1 - from.1);
        let len = (dx * dx + dy * dy).sqrt();
        if len < 0.01 {
            self.circle(from.0, from.1, r, c, alpha);
            return;
        }
        let vert = dy.abs() > dx.abs();
        let (x, y, du, dv) = if vert {
            (from.1, from.0, dy, dx)
        } else {
            (from.0, from.1, dx, dy)
        };
        let (limit, other) = if vert {
            (self.height, self.width)
        } else {
            (self.width, self.height)
        };
        let x1 = x + du;
        let margin = r + 1.;
        for i in (x.min(x1) - margin) as usize..((x.max(x1) + margin + 1.) as usize).min(limit) {
            let u = i as f32 + 0.5 - x;
            let mid = y + (u / du).clamp(0., 1.) * dv;
            for j in (mid - 1.5 * margin) as usize..((mid + 1.5 * margin + 1.) as usize).min(other)
            {
                let v = j as f32 + 0.5 - y;
                let t = ((u * du + v * dv) / (len * len)).clamp(0., 1.);
                let a = u - du * t;
                let b = v - dv * t;
                let amount = (r + 0.5 - (a * a + b * b).sqrt()).clamp(0., 1.) * alpha;
                if vert {
                    self.blend(j, i, c, amount)
                } else {
                    self.blend(i, j, c, amount)
                }
            }
        }
    }
    fn arc(
        &mut self,
        cx: f32,
        cy: f32,
        r: f32,
        thick: f32,
        start: f32,
        angle: f32,
        color: Color,
        alpha: f32,
    ) {
        let steps = (angle.abs() * r.max(1.) / 4.).ceil().clamp(8., 440.) as usize;
        let mut at = (cx + start.cos() * r, cy + start.sin() * r);
        for i in 1..=steps {
            let t = start + angle * i as f32 / steps as f32;
            let next = (cx + t.cos() * r, cy + t.sin() * r);
            self.line(at, next, thick, color, alpha);
            at = next;
        }
    }
    fn ball(&mut self, x: f32, y: f32, r: f32, base: Color, rim: Color, phase: f32, metal: bool) {
        // Analytic normals of the forward hemisphere under a key and a rim light.
        for py in (y - r - 1.) as usize..((y + r + 2.) as usize).min(self.height) {
            let ny = (py as f32 + 0.5 - y) / r;
            for px in (x - r - 1.) as usize..((x + r + 2.) as usize).min(self.width) {
                let nx = (px as f32 + 0.5 - x) / r;
                let d = nx * nx + ny * ny;
                if d > 1. + 1. / r {
                    continue;
                }
                let nz = (1. - d).max(0.).sqrt();
                let diffuse = (-0.65 * nx - 0.58 * ny + 0.49 * nz).max(0.);
                let rimlight = (0.72 * nx - 0.6 * ny - 0.31 * nz).max(0.);
                let edge = (1. - nz).powi(3);
                let mut out;
                if metal {
                    let refl_y = 2. * ny * nz;
                    let refl_x = 2. * nx * nz;
                    let spec = (1.
                        - ((refl_x + 0.45).abs() * 1.5).powi(8)
                        - ((refl_y + 0.6).abs() * 7.).powi(4))
                    .clamp(0., 1.);
                    let stripe =
                        (1. - ((refl_x - 0.73).abs() * 8.).powi(2)).max(0.) * (1. - ny.abs());
                    out = base.light(0.1 + 0.88 * diffuse + 0.14 * ny.max(0.));
                    out = out
                        .mix(WHITE, 0.91 * spec)
                        .mix(rim, 0.7 * stripe + 0.65 * edge + 0.65 * rimlight);
                } else {
                    let a = ny + 0.13 * nx;
                    let bands = (a * 26. + (nx * 7. + phase).sin() * (1. - ny.abs()) * 0.6).sin();
                    let fine = (a * 175. + (nx * 21. - phase).sin() * 1.6).cos();
                    let b = (0.5 + bands * 0.22 + fine * 0.045).clamp(0., 1.);
                    out = base.mix(rim, b).light(0.055 + 1.24 * diffuse);
                    out = out.mix(rim, edge * (0.23 + diffuse * 0.65));
                }
                self.blend(px, py, out, (0.5 + r * (1. - d.sqrt())).clamp(0., 1.))
            }
        }
    }
}

type Palette = [Color; 5];

fn orbital(b: &mut Canvas, t: f32, c: Palette) {
    let a = TAU * t;
    let s = b.s;
    let (x, y) = (
        b.cx + 0.055 * s * a.sin(),
        b.cy - 0.055 * s + 0.018 * s * a.cos(),
    );
    let radius = s * (0.198 + 0.02 * (1. - a.cos()));
    b.background(c[0].light(0.14), c[1].light(0.41), 0.36, 0.3);
    for i in 0..850 {
        let dx = rand(i * 5);
        let dy = rand(i * 5 + 1);
        let amp = rand(i * 5 + 2);
        let r = (0.00028 + 0.0013 * amp.powi(5)) * s;
        b.circle(
            b.w * dx + 5. * amp * a.cos(),
            b.h * dy + 3. * amp * a.sin(),
            r.max(0.42),
            WHITE,
            0.15 + 0.46 * amp + 0.14 * (a + amp * TAU).cos(),
        )
    }
    b.glow(x - 0.18 * s, y - 0.19 * s, 0.43 * s, 0.38 * s, c[2], 0.52);
    b.glow(x, y, radius * 1.7, radius * 1.7, c[3], 0.31);
    let inc = 0.25 + a.cos() * 0.06;
    let tilt = -0.26 + a.sin() * 0.045;
    let (sn, cs) = tilt.sin_cos();
    let project = |u: f32, v: f32| (x + cs * u - sn * v, y + sn * u + cs * v);
    for side in 0..=1 {
        if side == 1 {
            b.ball(x, y, radius, c[2], c[4], a, false)
        }
        for j in 0..37 {
            let dist = radius * (1.22 + j as f32 * 0.024);
            if (18..=20).contains(&j) || (26..=29).contains(&j) {
                continue;
            }
            let tint = c[2].mix(c[4], rand(j + 3));
            let mut point = project(if side == 0 { -dist } else { dist }, 0.);
            for k in 1..=90 {
                let ang = PI * ((1 - side) as f32 + k as f32 / 90.);
                let (v, u) = ang.sin_cos();
                let next = project(u * dist, v * dist * inc);
                let shadow = if side == 0 || u < 0.32 {
                    1.
                } else {
                    0.25 + 0.75 * ease((u - 0.32) * 2.)
                };
                b.line(
                    point,
                    next,
                    (s * 0.0009).max(0.48),
                    tint,
                    shadow * (0.18 + 0.45 * rand(j)),
                );
                point = next
            }
        }
        for i in 0..2 {
            let theta = a * (i as f32 + 1.) + i as f32 * 3.1 + 0.53;
            if (theta.sin() >= 0.) != (side == 1) {
                continue;
            }
            let (mx, my) = project(theta.cos() * 0.45 * s, theta.sin() * 0.315 * s);
            let mr = (0.03 + 0.008 * theta.sin()) * s;
            b.glow(mx, my, mr * 2.6, mr * 2.6, c[2], 0.24);
            b.ball(mx, my, mr, c[3], c[4], theta, false);
        }
    }
}

fn pendulum(b: &mut Canvas, t: f32, c: Palette) {
    let (s, x, y) = (b.s, b.cx, b.cy);
    let a = t * TAU;
    let angle = 0.34 + 0.27 * (a + 1.).sin();
    let (sn, cs) = angle.sin_cos();
    let length = 0.434;
    let radius = 0.058;
    let swing = 0.447 * (a * 2.).cos();
    let pixel = |u: f32, v: f32, z: f32| {
        let xx = u * cs + sn * z;
        let zz = z * cs - u * sn;
        let depth = zz * 0.968 + 0.25 * v;
        let k = 2.2 / (2.2 - depth);
        (x + s * xx * k, y + s * (v * 0.968 - zz * 0.25) * k, s * k)
    };
    b.background(c[0].light(0.48), c[1], 0.41 + 0.1 * a.cos(), 0.55);
    b.glow(x, y + 0.27 * s, 0.72 * s, 0.15 * s, c[2], 0.16);
    for z in [-0.138, 0.138] {
        let (x1, y1, k) = pixel(-0.377, -0.29, z);
        let (x2, y2, _) = pixel(0.377, -0.29, z);
        for (h, color) in [(0.007, c[0]), (0.002, c[4])] {
            b.line((x1, y1 - h * s), (x2, y2 - h * s), h * k, color, 1.);
        }
        for side in [-0.377, 0.377] {
            let (x1, y1, _) = pixel(side, -0.29, z);
            let (x2, y2, k) = pixel(side, 0.257, z);
            b.line((x1, y1), (x2, y2), k * 0.005, c[0], 1.);
            b.line(
                (x1 - 0.003 * k, y1),
                (x2 - 0.003 * k, y2),
                k * 0.0015,
                c[3],
                0.91,
            );
        }
    }
    for i in (0..5).rev() {
        let origin = (i as f32 - 2.) * radius * 2.;
        let offset = match i {
            0 => swing.min(0.),
            4 => swing.max(0.),
            _ => 0.,
        };
        let u = origin + length * offset.sin();
        let v = length * offset.cos() - 0.29;
        let (cx, cy, k) = pixel(u, v, 0.);
        let (sx, sy, _) = pixel(u, 0.25, 0.);
        let r = k * radius;
        b.glow(sx, sy, r * 1.65, 0.32 * r, BLACK, 0.75 - offset.abs());
        for z in [-0.138, 0.138] {
            let (px, py, _) = pixel(origin, -0.29, z);
            b.line((px, py), (cx, cy), 0.0011 * s, c[4], 0.7);
            b.circle(px, py, s * 0.005, c[2], 1.);
        }
        b.ball(
            cx,
            cy,
            r,
            if i == 0 || i == 4 { c[3] } else { c[2] },
            c[4],
            a,
            true,
        );
    }
}

fn wave(b: &mut Canvas, t: f32, c: Palette) {
    let a = t * TAU;
    b.background(c[0].light(0.39), c[1].light(0.72), 0.52, 0.55);
    let s = b.s;
    let cx = b.cx;
    let cy = b.cy;
    let (sn, cs) = (a.sin() * 0.32).sin_cos();
    for i in 0..70 {
        let v = i as f32 / 69.;
        let z = 1.6 * (v - 0.52);
        let mut last = None;
        for j in 0..115 {
            let x = ((j as f32) / 114. - 0.5) * 2.36;
            let height =
                0.106 * (x * 6.6 + z * 3.3 - a).cos() + 0.065 * (x * 3.4 - z * 7.2 + a * 2.).sin();
            let depth = x * sn + z * cs;
            let k = s * 1.76 / (2.2 - depth);
            let p = (
                cx + (x * cs - sn * z) * k,
                cy + (0.29 * depth - height + 0.03) * k,
            );
            let color = c[2]
                .mix(c[3], (height + 0.12) * 3.7)
                .mix(c[4], ease((height - 0.06) * 8.));
            if let Some(from) = last {
                if i % 4 == 0 {
                    b.line(from, p, (s * 0.00055).max(0.42), color, 0.29 + v * 0.18);
                }
            }
            b.circle(
                p.0,
                p.1,
                (k * (0.0016 + 0.0014 * v)).max(0.48),
                color,
                0.4 + 0.55 * v,
            );
            last = Some(p);
        }
    }
}
fn graphics(b: &mut Canvas, t: f32, c: Palette, style: u32, values: &[f32]) {
    let (s, w, h) = (b.s, b.w, b.h);
    let ramp = ease(t * 2.8);
    let (x, y) = (b.cx, b.cy);
    match style {
        3 => {
            b.background(c[0], c[1].light(0.78), 0.48, 0.4);
            for i in (0..9).rev() {
                let d = i as f32 / 9.;
                let a = (t + 0.055 * d) * TAU;
                let k = s * (0.14 + 0.34 * d);
                let angle = a + 2.6 * d;
                let thick = s * (0.009 + 0.01 * d);
                b.arc(
                    x,
                    y,
                    k,
                    thick,
                    angle,
                    PI * (1.34 + 0.32 * a.sin()),
                    c[2].mix(c[4], d),
                    0.93,
                );
                b.circle(
                    x + k * angle.cos(),
                    y + k * angle.sin(),
                    thick * 1.35,
                    c[3],
                    1.,
                );
            }
            b.circle(x, y, 0.072 * s, c[3], 1.);
            b.circle(
                x + 0.015 * s * (TAU * t).cos(),
                y + 0.015 * s * (TAU * t).sin(),
                0.041 * s,
                c[0],
                1.,
            );
        }
        4 | 5 => {
            let left = w * 0.16;
            let right = w * 0.84;
            let bottom = h * 0.73;
            let top = h * 0.32;
            let chart_h = bottom - top;
            let column = (right - left) / values.len() as f32;
            b.rect(w * 0.10, h * 0.2, w * 0.80, h * 0.61, c[0], 0.94);
            for i in 0..5 {
                let y = bottom - (i as f32) * 0.25 * chart_h;
                b.line((left, y), (right, y), s * 0.0008, c[4], 0.22);
            }
            let mut last = None;
            let scale = values.iter().copied().fold(0.01f32, f32::max);
            for (i, v) in values.iter().enumerate() {
                let d = (i as f32 + 0.5) / (values.len() as f32);
                let x = left + d * (right - left);
                let y = bottom - chart_h * (*v / scale) * ease(3. * (t - 0.32 * d));
                let tint = c[2].mix(c[3], d);
                if style == 4 {
                    b.rect(x - 0.29 * column, y, column * 0.58, bottom - y, tint, 1.);
                    b.rect(x - 0.29 * column, y, column * 0.58, s * 0.004, c[4], ramp);
                } else {
                    if let Some(prev) = last {
                        b.line(prev, (x, y), s * 0.004, c[2], 1.)
                    }
                    b.circle(x, y, s * 0.013, c[4], 1.);
                    b.circle(x, y, s * 0.007, tint, 1.);
                    last = Some((x, y));
                }
            }
        }
        6 => {
            b.rect(0., h - s * 0.018, w, s * 0.018, c[0], 0.72);
            b.rect(0., h - s * 0.018, w * t, s * 0.018, c[3], 1.);
        }
        7 => {
            let span = (w * 0.61) * ramp;
            b.rect(w * 0.06, h * 0.68, span, s * 0.155, c[0], 0.9);
            b.rect(w * 0.06, h * 0.68, s * 0.009, s * 0.155, c[3], ramp);
            b.rect(
                w * 0.06,
                h * 0.68 + s * 0.155,
                span * 0.74,
                s * 0.006,
                c[2],
                1.,
            );
        }
        8 => {
            let r = s * 0.19;
            b.arc(x, y, r, s * 0.019, -PI / 2., TAU, c[1], 0.78);
            b.arc(x, y, r, s * 0.019, -PI / 2., TAU * t, c[3], 1.);
            b.circle(
                x + r * (t * TAU).sin(),
                y - r * (t * TAU).cos(),
                s * 0.027,
                c[4],
                1.,
            );
        }
        9 => {
            for i in 0..260 {
                let p = (t + rand(i * 11)).fract();
                let u = (rand(i * 11 + 1) - 0.5) * w;
                let q = s * (0.003 + 0.006 * rand(i * 11 + 2));
                let xx = x + u + 0.048 * s * (p * TAU + rand(i * 11 + 7) * 6.).cos();
                let yy = h * (1.08 - p * 1.16);
                b.glow(
                    xx,
                    yy,
                    q * 1.8,
                    q * 1.8,
                    c[3].mix(c[4], rand(i)),
                    (PI * p).sin() * 0.94,
                );
            }
        }
        _ => {}
    }
}

/// Styles 0–3 are opaque scenes. Styles 4–9 can be composited as alpha layers.
pub fn paint(
    width: usize,
    height: usize,
    phase: f64,
    style: u32,
    palette: &[u8],
    samples: &[f64],
    out: &mut [u8],
) -> bool {
    if !(2..=8192).contains(&width)
        || !(2..=8192).contains(&height)
        || !phase.is_finite()
        || style > 9
        || palette.len() != 15
        || out.len() != width * height * 4
        || samples.is_empty()
        || samples.len() > 1024
        || samples
            .iter()
            .any(|v| !v.is_finite() || *v < 0. || *v > 1e9)
    {
        return false;
    }
    let mut colors = [BLACK; 5];
    for (i, rgb) in palette.chunks_exact(3).enumerate() {
        colors[i] = Color(rgb[0] as f32, rgb[1] as f32, rgb[2] as f32);
    }
    let values: Vec<f32> = samples.iter().map(|v| *v as f32).collect();
    let t = phase.clamp(0., 1.) as f32;
    let w = width as f32;
    let h = height as f32;
    if style >= 4 {
        out.fill(0)
    }
    let mut b = Canvas {
        width,
        height,
        out,
        w,
        h,
        s: w.min(h),
        cx: w / 2.,
        cy: h / 2.,
    };
    match style {
        0 => orbital(&mut b, t, colors),
        1 => pendulum(&mut b, t, colors),
        2 => wave(&mut b, t, colors),
        _ => graphics(&mut b, t, colors, style, &values),
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn scene_frames_are_seekable_and_have_valid_alpha() {
        let colors = [
            1, 2, 8, 27, 47, 92, 14, 195, 157, 240, 150, 60, 255, 235, 180,
        ];
        for style in 0..10 {
            let mut a = vec![0; 144 * 256 * 4];
            let mut b = a.clone();
            assert!(paint(144, 256, 0.07, style, &colors, &[2., 5., 3.], &mut a));
            assert!(paint(144, 256, 0.66, style, &colors, &[2., 5., 3.], &mut b));
            assert_ne!(a, b, "style {style} should be animated");
            assert!(paint(144, 256, 0.07, style, &colors, &[2., 5., 3.], &mut b));
            assert_eq!(a, b);
            assert_eq!(style >= 4, a.chunks_exact(4).any(|p| p[3] == 0));
        }
    }
    #[test]
    fn rejects_bad_payloads() {
        let mut b = [0; 16];
        assert!(!paint(2, 2, f64::NAN, 0, &[0; 15], &[1.], &mut b));
        assert!(!paint(2, 2, 0., 1, &[0; 15], &[-1.], &mut b));
        assert!(!paint(2, 2, 0., 1, &[0; 15], &[1.], &mut b[..15]));
        assert!(!paint(2, 2, 0., 1, &[0; 15], &[], &mut b));
    }
}
