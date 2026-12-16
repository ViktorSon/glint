struct Out {
    @builtin(position) pos: vec4<f32>,
    @location(0) p: vec2<f32>,
    @location(1) @interpolate(flat) rect: vec4<f32>,
    @location(2) @interpolate(flat) radii: vec4<f32>,
    @location(3) @interpolate(flat) fill: vec4<f32>,
    @location(4) @interpolate(flat) border: vec4<f32>,
    @location(5) @interpolate(flat) params: vec4<f32>,
    @location(6) @interpolate(flat) uv: vec4<f32>,
    @location(7) @interpolate(flat) clip: vec4<f32>,
    @location(8) @interpolate(flat) fade: vec4<u32>,
};

// Layer composites use `vs` even with GPU springs: the layer's contents already sampled the
// retained instance tracks using their original absolute instance indices.
@vertex
fn vs(i: In) -> Out {
    return base_vs(i);
}

fn base_vs(i: In) -> Out {
    let corner = vec2<f32>(f32(i.vi & 1u), f32(i.vi >> 1u));
    let kind = i.params.y;
    var grow = 1.0 + i.params.z * 2.0;
    if (kind > 0.5 && kind < 1.5) {
        grow = i.params.z * 3.0 + 1.0;
    } else if (kind > 1.5 && kind < 2.5) {
        grow = 0.0;
    } else if (kind > 2.5 && kind < 3.5) {
        grow = 1.0;
    } else if (kind > 4.5 && kind < 9.5) {
        grow = 1.0;
    }
    var lo = i.rect.xy - vec2<f32>(grow);
    // Effect slots (kind 12) reserve their place in the stream and cover no pixels.
    let size = select(i.rect.zw + vec2<f32>(2.0 * grow), vec2<f32>(0.0), kind > 11.5);
    var hi = lo + size;
    // One band of a big shadow or border ring rasterizes only its window (runtime/bands.rs).
    // Neighbouring bands compute a shared edge the same way, so they meet without a seam.
    if (kind < 1.5 && i.uv.z < 0.0) {
        lo = max(lo, i.rect.xy + i.uv.xy);
        hi = max(min(hi, i.rect.xy + vec2<f32>(-i.uv.z, i.uv.w)), lo);
    }
    // Clip axis-aligned quads against `i.clip` with a ±1 px AA apron so clipped-out regions
    // never rasterize. Non-rotated fragment paths derive coordinates from `i.pos.xy`, not `i.p`,
    // and `clip_alpha_stops` is strictly 0 beyond ±0.5 px. Skip rotated glyphs and turned layers.
    let rotated_quad = (kind > 1.5 && kind < 2.5 && i.params.x != 0.0)
        || (kind > 7.5 && kind < 8.5 && i.border.y != 0.0);
    let clip_finite = all((bitcast<vec4<u32>>(i.clip) & vec4<u32>(0x7F800000u)) < vec4<u32>(0x71000000u));
    let quad_finite = all((bitcast<vec4<u32>>(vec4<f32>(lo, hi)) & vec4<u32>(0x7F800000u)) < vec4<u32>(0x7F800000u));
    if (!rotated_quad && clip_finite && quad_finite) {
        if (i.clip.z <= i.clip.x || i.clip.w <= i.clip.y) {
            hi = lo;
        } else {
            lo = max(lo, i.clip.xy - vec2<f32>(1.0));
            hi = min(hi, i.clip.zw + vec2<f32>(1.0));
            if (hi.x <= lo.x || hi.y <= lo.y) {
                hi = lo;
            }
        }
    }
    let p = select(lo, hi, corner > vec2<f32>(0.5));
    var screen = p;
    // Icon loops rotate the quad, not its atlas allocation. Local p still samples the glyph.
    if (kind > 1.5 && kind < 2.5 && i.params.x != 0.0) {
        let center = i.rect.xy + i.rect.zw * 0.5;
        let q = p - center;
        let c = cos(i.params.x);
        let s = sin(i.params.x);
        screen = center + vec2<f32>(c * q.x - s * q.y, s * q.x + c * q.y);
    }
    // A turned layer composite (`Instance::turned`): border.y radians about border.zw.
    if (kind > 7.5 && kind < 8.5 && i.border.y != 0.0) {
        let q = p - i.border.zw;
        let c = cos(i.border.y);
        let s = sin(i.border.y);
        screen = i.border.zw + vec2<f32>(c * q.x - s * q.y, s * q.x + c * q.y);
    }
    var o: Out;
    let size_px = select(g.viewport, projection.zw, projection.z > 0.0);
    let local = screen - projection.xy;
    o.pos = vec4<f32>(local.x / size_px.x * 2.0 - 1.0, 1.0 - local.y / size_px.y * 2.0, 0.0, 1.0);
    o.p = p;
    o.rect = i.rect;
    o.radii = i.radii;
    o.fill = i.fill;
    o.border = i.border;
    o.params = i.params;
    o.uv = i.uv;
    o.clip = i.clip;
    o.fade = i.fade;
    return o;
}
