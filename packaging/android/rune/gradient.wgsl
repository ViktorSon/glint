fn border_over(fill: vec4<f32>, edge: vec4<f32>, d: f32, inner_d: f32, soft: f32, bw: f32, opacity: f32, shrink: bool) -> vec4<f32> {
    let cov = clamp(0.5 - d / (soft * 2.0), 0.0, 1.0);
    let ring = max(cov - clamp(0.5 - inner_d / (soft * 2.0), 0.0, 1.0), 0.0);
    let hide = clamp(edge.a / clamp(opacity, 1e-6, 1.0), 0.0, 1.0);
    let under = clamp(0.5 - (d + select(0.0, bw * 0.5, shrink && hide > 0.999)) / (soft * 2.0), 0.0, 1.0);
    return edge * ring + fill * (under * (1.0 - hide * ring));
}

@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let center = i.rect.xy + half;
    let d = sd_rounded(screen - center, half, i.radii);
    let t = clamp((screen.y - i.rect.y) / max(i.rect.w, 1.0), 0.0, 1.0);
    let soft = max(i.params.z, 0.5);
    let bw = i.params.x;
    if (bw > 0.0 && i.fill.a <= 0.0 && (d > soft * 2.0 || d + bw < -soft * 2.0)) {
        discard;
    }
    var col: vec4<f32>;
    if (bw > 0.0) {
        col = border_over(i.fill, mix(i.border, i.uv, t), d, d + bw, soft, bw, i.params.w, any(i.radii != vec4<f32>(0.0)));
    } else {
        col = mix(i.fill, i.uv, t) * clamp(0.5 - d / (soft * 2.0), 0.0, 1.0);
    }
    return col * clip_alpha_stops(screen, i.clip, i.fade, g.flags.zw);
}
