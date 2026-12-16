fn layer_load(t: vec2<i32>, clamp_unit: bool) -> vec4<f32> {
    let c = textureLoad(images, t, 0);
    return select(c, clamp(c, vec4<f32>(0.0), vec4<f32>(1.0)), clamp_unit);
}

// A texel of a layer `size` pixels across; transparent outside it.
fn layer_texel(t: vec2<i32>, size: vec2<f32>, clamp_unit: bool) -> vec4<f32> {
    if (any(t < vec2<i32>(0)) || any(t >= vec2<i32>(size))) { return vec4<f32>(0.0); }
    return layer_load(t, clamp_unit);
}

@fragment
fn fs(i: Out) -> @location(0) vec4<f32> {
    // Filters consume unmasked source pixels. Decode the same packed clip as primitives
    // only here, on the completed layer, including the radius in word 3.
    let screen = i.pos.xy + projection.xy;
    var p = screen - i.rect.xy;
    // Float intermediates accumulate One/One without saturation. Saturate each texel before
    // bilinear filtering and before applying this scope's opacity so resampling and nesting
    // preserve plus-lighter's bounded coverage.
    let additive = i.params.x == 1.0;
    var color: vec4<f32>;
    if (i.border.y != 0.0) {
        // Turned: sample the upright contents where this pixel turns back to, bilinearly,
        // with nothing outside the layer.
        let q = screen - i.border.zw;
        let c = cos(i.border.y);
        let s = sin(i.border.y);
        p = i.border.zw + vec2<f32>(c * q.x + s * q.y, c * q.y - s * q.x) - i.rect.xy;
        let local = p - vec2<f32>(0.5);
        let base = floor(local);
        let f = local - base;
        let t0 = vec2<i32>(base);
        color = mix(mix(layer_texel(t0, i.rect.zw, additive), layer_texel(t0 + vec2<i32>(1, 0), i.rect.zw, additive), f.x),
                    mix(layer_texel(t0 + vec2<i32>(0, 1), i.rect.zw, additive), layer_texel(t0 + vec2<i32>(1, 1), i.rect.zw, additive), f.x), f.y);
    } else if (any(p < vec2<f32>(0.0)) || any(p >= i.rect.zw)) {
        discard;
    } else if (i.uv.z > 0.0) {
        let local = p * i.uv.zw / i.rect.zw - vec2<f32>(0.5);
        let hi = max(vec2<i32>(i.uv.zw) - vec2<i32>(1), vec2<i32>(0));
        let base = floor(local);
        let f = local - base;
        let t0 = clamp(vec2<i32>(base), vec2<i32>(0), hi);
        let t1 = clamp(vec2<i32>(base) + vec2<i32>(1, 1), vec2<i32>(0), hi);
        color = mix(mix(layer_load(t0, additive), layer_load(vec2<i32>(t1.x, t0.y), additive), f.x),
                    mix(layer_load(vec2<i32>(t0.x, t1.y), additive), layer_load(t1, additive), f.x), f.y);
    } else {
        color = layer_load(vec2<i32>(floor(p)), additive);
    }
    return color * i.fill.a * clip_alpha_stops(screen, i.clip, i.fade, g.flags.zw) * hole_alpha(screen, i.radii);
}
