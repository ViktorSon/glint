fn edge(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>) -> f32 {
    let e = b - a;
    let l = max(length(e), 1e-6);
    let n = vec2<f32>(-e.y, e.x) / l;
    let s = select(-1.0, 1.0, dot(c - a, n) >= 0.0);
    return dot(p - a, n) * s;
}

fn owns(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>) -> bool {
    let swap = a.x > b.x || (a.x == b.x && a.y > b.y);
    let lo = select(a, b, swap);
    let hi = select(b, a, swap);
    let e = hi - lo;
    let side = e.x * (c.y - lo.y) - e.y * (c.x - lo.x);
    let v = e.x * (p.y - lo.y) - e.y * (p.x - lo.x);
    if (side > 0.0) { return v >= 0.0; }
    return v < 0.0;
}

fn soft(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>) -> f32 {
    let d = edge(p, a, b, c);
    let e = b - a;
    let t = dot(p - a, e) / max(dot(e, e), 1e-6);
    if (t < 0.0 || t > 1.0) { return select(0.0, 1.0, d >= 0.0); }
    return clamp(d + 0.5, 0.0, 1.0);
}

fn triangle(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>, aa: u32) -> f32 {
    var cov = 1.0;
    if ((aa & 1u) == 1u) { cov = cov * soft(p, a, b, c); } else if (!owns(p, a, b, c)) { return 0.0; }
    if ((aa & 2u) == 2u) { cov = cov * soft(p, b, c, a); } else if (!owns(p, b, c, a)) { return 0.0; }
    if ((aa & 4u) == 4u) { cov = cov * soft(p, c, a, b); } else if (!owns(p, c, a, b)) { return 0.0; }
    return cov;
}

@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let col = i.fill * triangle(screen, i.radii.xy, i.radii.zw, i.uv.xy, u32(i.params.x + 0.5));
    return col * clip_alpha_stops(screen, i.clip, i.fade, g.flags.zw);
}
