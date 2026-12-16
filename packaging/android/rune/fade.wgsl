fn fast_f16(h: u32) -> f32 {
    let sign = (h & 0x8000u) << 16u;
    let exp = (h >> 10u) & 0x1Fu;
    let mant = h & 0x03FFu;
    let sub = sign | bitcast<u32>(f32(mant) * (1.0 / 16777216.0));
    let norm = sign | ((exp + 112u) << 23u) | (mant << 13u);
    let inf_nan = sign | 0x7F800000u | (mant << 13u) | select(0u, 0x00400000u, mant != 0u);
    return bitcast<f32>(select(select(norm, inf_nan, exp == 31u), sub, exp == 0u));
}

struct FastFade {
    w: vec4<f32>,
    shift: vec4<f32>,
};

fn decode_fast_fade(fade: vec4<u32>) -> FastFade {
    if ((fade.x | fade.y | fade.z) == 0u) {
        return FastFade(vec4<f32>(0.0), vec4<f32>(0.0));
    }
    var w = vec4<f32>(
        fast_f16(fade.x & 0xFFFFu),
        fast_f16(fade.x >> 16u),
        fast_f16(fade.y & 0xFFFFu),
        fast_f16(fade.y >> 16u),
    );
    var sh = vec4<f32>(0.0);
    if (fade.z != 0u) {
        let offs = vec4<u32>(
            fade.z & 0x7Fu,
            (fade.z >> 8u) & 0x7Fu,
            (fade.z >> 16u) & 0x7Fu,
            (fade.z >> 24u) & 0x7Fu,
        );
        let is_on = offs < vec4<u32>(127u);
        w = select(vec4<f32>(0.0), w, is_on);
        let has_off = offs > vec4<u32>(0u);
        sh = select(vec4<f32>(0.0), vec4<f32>(offs) * (1.0 / 127.0) * abs(w), has_off);
    }
    return FastFade(w, sh);
}

fn clip_fast(screen: vec2<f32>, clip: vec4<f32>, fw: vec4<f32>, fshift: vec4<f32>) -> f32 {
    let h = vec4<f32>(screen - clip.xy, clip.zw - screen);
    let hard = clamp(h + vec4<f32>(0.5), vec4<f32>(0.0), vec4<f32>(1.0));
    if (all(fw == vec4<f32>(0.0))) {
        return hard.x * hard.y * hard.z * hard.w;
    }
    let raw = h + fshift;
    let aw = max(abs(fw), vec4<f32>(1e-6));
    let t = clamp(raw / aw, vec4<f32>(0.0), vec4<f32>(1.0));
    let sm = t * t * (vec4<f32>(3.0) - 2.0 * t);
    let rv = select(sm, t, fw < vec4<f32>(0.0));
    let shifted = select(rv, min(hard, rv), fshift > vec4<f32>(0.0));
    let e = select(hard, shifted, fw != vec4<f32>(0.0));
    return e.x * e.y * e.z * e.w;
}
