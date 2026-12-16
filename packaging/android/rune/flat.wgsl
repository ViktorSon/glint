struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) @interpolate(flat) rect: vec4<f32>,
    @location(1) @interpolate(flat) fill: vec4<f32>,
    @location(2) @interpolate(flat) soft: f32,
    @location(3) @interpolate(flat) clip: vec4<f32>,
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
    var o: Out;
    o.pos = vec4<f32>(local.x / size_px.x * 2.0 - 1.0, 1.0 - local.y / size_px.y * 2.0, 0.0, 1.0);
    o.rect = i.rect;
    o.fill = i.fill;
    o.soft = max(i.params.z, 0.5) * 2.0;
    o.clip = i.clip;
    return o;
}
@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let q = abs(screen - (i.rect.xy + half)) - half;
    let cov = clamp(0.5 - max(q.x, q.y) / i.soft, 0.0, 1.0);
    let e = clamp(vec4<f32>(screen - i.clip.xy, i.clip.zw - screen) + vec4<f32>(0.5), vec4<f32>(0.0), vec4<f32>(1.0));
    let source = i.fill * (cov * e.x * e.y * e.z * e.w);
    if (g.flags.y > 0.5 && projection.z == 0.0 && i.fill.a < 1.0) {
        return round(clamp(source, vec4<f32>(0.0), vec4<f32>(1.0)) * 255.0) / 255.0;
    }
    return source;
}
