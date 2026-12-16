struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) @interpolate(flat) rect: vec4<f32>,
    @location(1) @interpolate(flat) fill: vec4<f32>,
    @location(2) @interpolate(flat) gamma: f32,
    @location(3) @interpolate(flat) uv: vec2<f32>,
    @location(4) @interpolate(flat) clip: vec4<f32>,
    @location(5) @interpolate(flat) gray_mask: f32,
    @location(6) @interpolate(flat) fade_w: vec4<f32>,
    @location(7) @interpolate(flat) fade_shift: vec4<f32>,
};

@vertex
fn vs(i: In) -> Out {
    if (i.fill.a <= 0.0 || i.clip.z <= i.clip.x || i.clip.w <= i.clip.y) {
        var empty: Out;
        empty.pos = vec4<f32>(0.0, 0.0, 2.0, 1.0);
        return empty;
    }
    let corner = vec2<f32>(f32(i.vi & 1u), f32(i.vi >> 1u));
    let lo = max(i.rect.xy, i.clip.xy - vec2<f32>(1.0));
    let hi = min(i.rect.xy + i.rect.zw, i.clip.zw + vec2<f32>(1.0));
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
    o.fill = i.fill;
    o.gamma = i.params.w;
    o.uv = i.uv.xy;
    o.clip = i.clip;
    o.gray_mask = select(0.0, 1.0, i.radii.w == 0.0 && i.radii.x == 0.0);
    o.fade_w = ff.w;
    o.fade_shift = ff.shift;
    return o;
}
@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let texel = vec2<i32>(i.uv + floor(screen - i.rect.xy));
    let cov = textureLoad(atlas, texel, 0).r;
    if (cov == 0.0 && i.gamma > 0.0) { discard; }
    var alpha = cov;
    if (i.gamma != 1.0) { alpha = pow(cov, i.gamma); }
    let clip = clip_fast(screen, i.clip, i.fade_w, i.fade_shift);
    let source = i.fill * (alpha * clip);
    if (g.flags.y > 0.5 && projection.z == 0.0 && i.gray_mask > 0.5) {
        return round(clamp(source, vec4<f32>(0.0), vec4<f32>(1.0)) * 255.0) / 255.0;
    }
    return source;
}
