struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) @interpolate(flat) rect: vec4<f32>,
    @location(1) @interpolate(flat) radii: vec4<f32>,
    @location(2) @interpolate(flat) fill: vec4<f32>,
    @location(3) @interpolate(flat) border: vec4<f32>,
    @location(4) @interpolate(flat) params: vec4<f32>,
    @location(5) @interpolate(flat) uv: vec4<f32>,
    @location(6) @interpolate(flat) clip: vec4<f32>,
    @location(7) @interpolate(flat) fade_w: vec4<f32>,
    @location(8) @interpolate(flat) fade_shift: vec4<f32>,
};

@vertex
fn vs(i: In) -> Out {
    if ((i.fill.a <= 0.0 && i.border.a <= 0.0) || i.clip.z <= i.clip.x || i.clip.w <= i.clip.y) {
        var empty: Out;
        empty.pos = vec4<f32>(0.0, 0.0, 2.0, 1.0);
        return empty;
    }
    let corner = vec2<f32>(f32(i.vi & 1u), f32(i.vi >> 1u));
    let grow = 1.0 + i.params.z * 2.0;
    var lo = i.rect.xy - vec2<f32>(grow);
    var hi = lo + i.rect.zw + vec2<f32>(2.0 * grow);
    if (i.uv.z < 0.0) {
        lo = max(lo, i.rect.xy + i.uv.xy);
        hi = max(min(hi, i.rect.xy + vec2<f32>(-i.uv.z, i.uv.w)), lo);
    }
    lo = max(lo, i.clip.xy - vec2<f32>(1.0));
    hi = min(hi, i.clip.zw + vec2<f32>(1.0));
    if (hi.x <= lo.x || hi.y <= lo.y) {
        var empty: Out;
        empty.pos = vec4<f32>(0.0, 0.0, 2.0, 1.0);
        return empty;
    }
    let p = select(lo, hi, corner > vec2<f32>(0.5));
    let size_px = select(g.viewport, projection.zw, projection.z > 0.0);
    let local = p - projection.xy;
    let ff = decode_fast_fade(i.fade);
    var o: Out;
    o.pos = vec4<f32>(local.x / size_px.x * 2.0 - 1.0, 1.0 - local.y / size_px.y * 2.0, 0.0, 1.0);
    o.rect = i.rect;
    o.radii = abs(i.radii);
    o.fill = i.fill;
    o.border = i.border;
    o.params = i.params;
    o.uv = i.uv;
    o.clip = i.clip;
    o.fade_w = ff.w;
    o.fade_shift = ff.shift;
    return o;
}

fn sd_circ(p: vec2<f32>, half: vec2<f32>, radii: vec4<f32>) -> f32 {
    if (all(radii == vec4<f32>(0.0))) {
        let q = abs(p) - half;
        return max(q.x, q.y);
    }
    var r = select(radii.x, radii.w, p.y > 0.0);
    if (p.x > 0.0) {
        r = select(radii.y, radii.z, p.y > 0.0);
    }
    r = min(r, min(half.x, half.y));
    let q = abs(p) - half + vec2<f32>(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, vec2<f32>(0.0))) - r;
}

@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let center = i.rect.xy + half;
    let d = sd_circ(screen - center, half, i.radii);
    let soft = max(i.params.z, 0.5);
    let bw = i.params.x;
    let w = i.uv;
    let sides = w.z >= 0.0 && any(w != vec4<f32>(0.0));
    if (i.fill.a <= 0.0 && !sides) {
        if (d > soft * 2.0 || d + bw < -soft * 2.0) {
            discard;
        }
    }
    var inner_d = d + bw;
    if (sides) {
        let ih = max(half - vec2<f32>(w.y + w.w, w.x + w.z) * 0.5, vec2<f32>(0.0));
        let ic = center + vec2<f32>(w.w - w.y, w.x - w.z) * 0.5;
        let cut = vec4<f32>(max(w.x, w.w), max(w.x, w.y), max(w.z, w.y), max(w.z, w.w));
        inner_d = sd_circ(screen - ic, ih, max(i.radii - cut, vec4<f32>(0.0)));
    }
    let cov = clamp(0.5 - d / (soft * 2.0), 0.0, 1.0);
    let ring = max(cov - clamp(0.5 - inner_d / (soft * 2.0), 0.0, 1.0), 0.0);
    let hide = clamp(i.border.a / clamp(i.params.w, 1e-6, 1.0), 0.0, 1.0);
    let shrink = !sides && any(i.radii != vec4<f32>(0.0));
    let under = clamp(0.5 - (d + select(0.0, bw * 0.5, shrink && hide > 0.999)) / (soft * 2.0), 0.0, 1.0);
    let col = i.border * ring + i.fill * (under * (1.0 - hide * ring));
    return col * clip_fast(screen, i.clip, i.fade_w, i.fade_shift);
}
