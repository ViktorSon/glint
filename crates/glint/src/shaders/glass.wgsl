// ---- glass: frost black + liquid glass optics -------------------------------------------------
// Circular-arc bezel refraction, smooth bicubic frost, subtle depth sheen, and a rock-steady
// studio directional rim light with zero hover jitter.

fn sdq(q: vec2<f32>) -> f32 {
    return sd_rounded(q, u.rect.zw * 0.5, u.radii);
}

fn grade(c: vec3<f32>) -> vec3<f32> {
    var col = c;
    let l = luma(col);
    col = mix(vec3<f32>(l), col, u.p1.y);
    let wp = u.p1.x;
    if (wp != 0.0) {
        col = mix(col, select(vec3<f32>(0.0), vec3<f32>(1.0), wp > 0.0), abs(wp));
    }
    if (u.p1.z != 0.0) {
        col = clamp((col - 0.5) * (1.0 + u.p1.z) + 0.5, vec3<f32>(0.0), vec3<f32>(1.0));
    }
    return col;
}

@fragment
fn fs_glass(@builtin(position) frag: vec4<f32>) -> @location(0) vec4<f32> {
    let k = max(u.misc.w, 0.5);
    let p = frag.xy;
    let half = u.rect.zw * 0.5;
    let center = u.rect.xy + half;
    let q = p - center;
    let sd = sdq(q);
    let clipped = rect_clip(p);
    let cov = clamp(0.5 - sd, 0.0, 1.0) * clipped;
    if (cov <= 0.0) { discard; }

    let dist = max(-sd, 0.0);
    let e = 1.0;
    let grad = vec2<f32>(
        sdq(q + vec2<f32>(e, 0.0)) - sdq(q - vec2<f32>(e, 0.0)),
        sdq(q + vec2<f32>(0.0, e)) - sdq(q - vec2<f32>(0.0, e)),
    ) * (0.5 / e);
    let gl = length(grad);
    let n2 = grad / max(gl, 1e-4);

    // Circular-arc bezel refraction: bends smoothly right at the rim and flattens cleanly inside.
    var disp = vec2<f32>(0.0);
    let width = max(u.p0.y, 1.0);
    if (dist < width && u.p0.x != 0.0) {
        let x = clamp(dist / width, 0.0, 1.0);
        let pull = max(1.0 - sqrt((2.0 - x) * x), 0.0);
        let mag = pull * min(abs(u.p0.x), min(u.rect.z, u.rect.w) * 0.45) * sign(u.p0.x);
        disp = -n2 * smoother(gl / 0.5) * mag;
    }
    let rc = p + disp;
    // Convert layer-local coordinates to window coordinates so backdrop sampling stays locked
    // even while the glass element animates inside an isolated layer.
    let wp = rc + u.misc.xy;

    let corner = abs((q.x * q.y) / max(half.x * half.y, 1.0));
    let ca = disp * u.p0.z * (0.45 + 0.75 * corner);
    let sigma = u.p0.w;
    var col: vec3<f32>;
    if (sigma < 0.0) {
        col = work(u.tint.rgb);
    } else {
        col = soften(bd, pyr, wp, sigma);
        if (u.p0.z > 0.0 && dot(ca, ca) > 0.25) {
            col.r = soften(bd, pyr, wp + ca, sigma).r;
            col.b = soften(bd, pyr, wp - ca, sigma).b;
        }
    }

    let is_light = u.view.w > 0.5;
    col = grade(col);
    let tint_rgb = select(work(u.tint.rgb), work(vec3<f32>(0.99, 0.99, 1.0)), is_light);
    col = mix(col, tint_rgb, select(u.tint.a, clamp(u.tint.a + 0.14, 0.0, 0.94), sigma < 0.0));

    // Gentle optical depth: velvety top atmospheric sheen and soft inner bevel lift.
    let white = work(vec3<f32>(1.0));
    let ny = clamp(q.y / max(half.y, 1.0), -1.0, 1.0);
    let top_sheen = (1.0 - smoothstep(-1.0, 0.25, ny)) * u.p1.w;
    let bevel = 1.0 - smoother(dist / max(width * 1.15, 1.0));
    let lift = u.p1.w * bevel * bevel;
    if (is_light) {
        col = col + (white - col) * (lift * 0.26 + top_sheen * 0.16);
    } else {
        col = col * (1.0 + lift * 0.60) + white * (lift * 0.055 + top_sheen * 0.065);
    }

    // Minimalist studio glass rim: smooth luminous top-edge key highlight + gentle wraparound.
    let rim_w = u.p2.w * k;
    if (rim_w > 0.0) {
        let ldir = normalize(vec2<f32>(-0.35, -0.94));
        let align = dot(n2, ldir);
        let key_side = clamp(align, 0.0, 1.0);
        let echo_side = clamp(-align, 0.0, 1.0);
        let directional = pow(key_side, 1.50) + pow(echo_side, 1.85) * 0.42;

        // Smooth antialiased inner falloff at a fixed physical rim thickness (no subpixel crawling).
        let eff_w = max(rim_w * 1.05, 1.0);
        let edge_line = 1.0 - smoother(dist / eff_w);

        let up = clamp(0.5 - 0.5 * n2.y, 0.0, 1.0);
        let nrm = normalize(vec3<f32>(-n2.x, -n2.y, 1.20));
        let spec_hit = pow(max(dot(nrm, normalize(vec3<f32>(-ldir, 0.88))), 0.0), max(u.p2.y, 1.0))
            + pow(max(dot(nrm, normalize(vec3<f32>(ldir, 0.88))), 0.0), max(u.p2.y, 1.0)) * 0.35;

        if (is_light) {
            let hair = edge_line * (0.095 + 0.045 * (1.0 - up));
            col = mix(col, vec3<f32>(0.0), hair);
            let shine = clamp((directional * 0.40 + spec_hit * u.p2.x) * edge_line, 0.0, 0.26);
            col = mix(col, white, shine);
        } else {
            let base_rim = u.p2.z * edge_line * (0.50 + 0.50 * up);
            let shine = (directional * u.p2.x * 0.78 + spec_hit * u.p2.x * 0.45) * edge_line;
            let rim = clamp(base_rim + shine, 0.0, 0.30);
            col = mix(col, white, rim);
        }
    }

    col = col + (ign(p + u.misc.xy) - 0.5) * (1.2 / 255.0);
    let a = cov * u.p3.y;
    return vec4<f32>(max(col, vec3<f32>(0.0)) * a, a);
}
