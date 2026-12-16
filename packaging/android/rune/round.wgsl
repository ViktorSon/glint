struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) @interpolate(flat) rect: vec4<f32>,
    @location(1) @interpolate(flat) radii: vec4<f32>,
    @location(2) @interpolate(flat) fill: vec4<f32>,
    @location(3) @interpolate(flat) soft: f32,
    @location(4) @interpolate(flat) clip: vec4<f32>,
    @location(5) @interpolate(flat) fade_w: vec4<f32>,
    @location(6) @interpolate(flat) fade_shift: vec4<f32>,
};

@vertex
fn vs(i: In) -> Out {
    if (i.fill.a <= 0.0 || i.clip.z <= i.clip.x || i.clip.w <= i.clip.y) {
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
    o.soft = max(i.params.z, 0.5) * 2.0;
    o.clip = i.clip;
    o.fade_w = ff.w;
    o.fade_shift = ff.shift;
    return o;
}
@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let p = screen - (i.rect.xy + half);
    var r = select(i.radii.x, i.radii.w, p.y > 0.0);
    if (p.x > 0.0) {
        r = select(i.radii.y, i.radii.z, p.y > 0.0);
    }
    r = min(r, min(half.x, half.y));
    let q = abs(p) - half + vec2<f32>(r);
    let d = min(max(q.x, q.y), 0.0) + length(max(q, vec2<f32>(0.0))) - r;
    let cov = clamp(0.5 - d / i.soft, 0.0, 1.0);
    let clip = clip_fast(screen, i.clip, i.fade_w, i.fade_shift);
    let source = i.fill * (cov * clip);
    if (g.flags.y > 0.5 && projection.z == 0.0 && i.fill.a < 1.0) {
        return round(clamp(source, vec4<f32>(0.0), vec4<f32>(1.0)) * 255.0) / 255.0;
    }
    return source;
}
