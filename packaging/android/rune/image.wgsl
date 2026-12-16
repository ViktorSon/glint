struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) @interpolate(flat) rect: vec4<f32>,
    @location(1) @interpolate(flat) radii: vec4<f32>,
    @location(2) @interpolate(flat) fill: vec4<f32>,
    @location(3) @interpolate(flat) flags_a: u32,
    @location(4) @interpolate(flat) uv: vec4<f32>,
    @location(5) @interpolate(flat) clip: vec4<f32>,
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
    let lo = max(i.rect.xy - vec2<f32>(1.0), i.clip.xy - vec2<f32>(1.0));
    let hi = min(i.rect.xy + i.rect.zw + vec2<f32>(1.0), i.clip.zw + vec2<f32>(1.0));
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
    o.flags_a = u32(max(i.params.z, 0.0) + 0.5);
    o.uv = i.uv;
    o.clip = i.clip;
    o.fade_w = ff.w;
    o.fade_shift = ff.shift;
    return o;
}

fn srgb_fast(v: vec3<f32>) -> vec3<f32> {
    let x = clamp(v, vec3<f32>(0.0), vec3<f32>(1.0));
    return 1.138 * sqrt(x) - 0.138 * x;
}

@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    let screen = i.pos.xy + projection.xy;
    let half = i.rect.zw * 0.5;
    let p = screen - (i.rect.xy + half);
    var cov = 1.0;
    if (any(i.radii != vec4<f32>(0.0))) {
        var r = select(i.radii.x, i.radii.w, p.y > 0.0);
        if (p.x > 0.0) {
            r = select(i.radii.y, i.radii.z, p.y > 0.0);
        }
        r = min(r, min(half.x, half.y));
        let q = abs(p) - half + vec2<f32>(r);
        let d = min(max(q.x, q.y), 0.0) + length(max(q, vec2<f32>(0.0))) - r;
        cov = clamp(0.5 - d, 0.0, 1.0);
    } else {
        let q = abs(p) - half;
        cov = clamp(0.5 - max(q.x, q.y), 0.0, 1.0);
    }
    if (cov <= 0.002) { discard; }
    let clip = clip_fast(screen, i.clip, i.fade_w, i.fade_shift);
    if (clip <= 0.002) { discard; }

    let premul = (i.flags_a & 1u) != 0u;
    let tinted = (i.flags_a & 2u) != 0u;
    let nearest = (i.flags_a & 4u) != 0u;
    let lo = i.uv.xy;
    let uv_pos = (screen - i.rect.xy) * i.uv.zw / i.rect.zw;
    // Use the byte view when the atlas guarantees opaque sRGB texels.
    let plain = (i.flags_a & 128u) != 0u && g.pad.x > 0.5 && g.flags.x > 0.5;
    var c: vec4<f32>;
    if (nearest) {
        let ilo = vec2<i32>(lo);
        let ihi = max(ilo + vec2<i32>(i.uv.zw) - vec2<i32>(1), ilo);
        let t = clamp(ilo + vec2<i32>(floor(uv_pos)), ilo, ihi);
        if (plain) {
            c = textureLoad(images_plain, t, 0);
        } else {
            c = textureLoad(images, t, 0);
        }
    } else {
        let tex_sz = vec2<f32>(textureDimensions(images));
        let clamped = clamp(lo + uv_pos, lo + vec2<f32>(0.5), max(lo + i.uv.zw - vec2<f32>(0.5), lo + vec2<f32>(0.5)));
        if (plain) {
            c = textureSampleLevel(images_plain, image_sampler, clamped / tex_sz, 0.0);
        } else {
            c = textureSampleLevel(images, image_sampler, clamped / tex_sz, 0.0);
        }
    }
    if (!premul && c.a < 0.999) {
        c = vec4<f32>(c.rgb * c.a, c.a);
    }
    if (tinted) {
        return i.fill * (c.a * cov * clip);
    }
    if (!plain && g.flags.x > 0.5 && c.a > 0.0) {
        c = vec4<f32>(srgb_fast(c.rgb / c.a) * c.a, c.a);
    }
    return c * (i.fill.a * cov * clip);
}
