@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let center = i.rect.xy + half;
    let d = sd_rounded(screen - center, half, i.radii);
    var col = vec4<f32>(0.0);
    // Radial (`uv.z > 0`), conic (`uv.z < 0`) or angled linear (`uv.z == 0`, `uv.w` = slant
    // tangent) gradient stop segment from `fill` at t0 (`params.x`) to `border` at t1
    // (`params.w`); `+ 2.0` marks an open interior stop boundary so adjacent segments
    // partition the quad without overlap.
    var gd = d;
    if (i.uv.z == 0.0 && i.uv.w != 0.0) {
        gd = sd_slanted(screen - center, half, i.radii, i.uv.w);
    }
    let soft = max(i.params.z, 0.5);
    let cov = clamp(0.5 - gd / (soft * 2.0), 0.0, 1.0);
    let t0_raw = i.params.x;
    let t1_raw = i.params.w;
    let lower_open = t0_raw >= 1.5;
    let upper_open = t1_raw >= 1.5;
    let t0 = select(t0_raw, t0_raw - 2.0, lower_open);
    let t1 = select(t1_raw, t1_raw - 2.0, upper_open);
    var t: f32;
    if (i.uv.z > 0.0) {
        t = length((screen - i.rect.xy - i.uv.xy) / i.uv.zw);
    } else if (i.uv.z < 0.0) {
        let q = screen - i.rect.xy - i.uv.xy;
        // Handle q.y == 0 explicitly so fast-math Metal atan2(q.x, -0.0) never flips sign.
        let horiz = select(1.57079633, -1.57079633, q.x < 0.0);
        let raw_a = select(atan2(q.x, -q.y), select(horiz, 0.0, q.x == 0.0), q.y == 0.0);
        let a = raw_a - i.uv.w;
        let turn = a * 0.159154943;
        t = turn - floor(turn);
    } else {
        t = 0.5 + dot(screen - center, i.uv.xy);
    }
    if ((lower_open && t < t0) || (upper_open && t >= t1)) {
        col = vec4<f32>(0.0);
    } else {
        let u = select(clamp((t - t0) / (t1 - t0), 0.0, 1.0), select(0.0, 1.0, t >= t0), t1 <= t0 + 1e-6);
        col = mix(i.fill, i.border, u) * cov;
    }
    return col * clip_alpha_stops(screen, i.clip, i.fade, g.flags.zw);
}
