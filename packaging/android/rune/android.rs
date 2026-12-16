//! Small Android shaders for Glint. Keep the general renderer for unsupported instances.
use super::super::{
    compile, PINNED_SLOTS, PINNED_SLOT_RECT_OPAQUE, PINNED_SLOT_FLAT, PINNED_SLOT_RECT_FAST,
    PINNED_SLOT_BORDER, PINNED_SLOT_IMAGE_FAST, PINNED_SLOT_GLYPH_ATLAS, PINNED_SLOT_LAYER,
    PINNED_SLOT_GRADIENT, PINNED_SLOT_RADIAL, PINNED_SLOT_SHADOW, PINNED_SLOT_TRIANGLE,
};
use super::{Blend, Renderer};

impl Renderer {
    pub(super) fn android_pipelines(&self, device: &rune_gpu::Device) -> Vec<Option<rune_gpu::RenderPipeline>> {
        let mut pipelines: Vec<_> = (0..PINNED_SLOTS).map(|_| None).collect();
        macro_rules! build {
            ($slot:ident, $name:literal) => {{
                let source = include_str!(concat!("../android/", $name, ".wgsl"));
                let blend = ($slot != PINNED_SLOT_RECT_OPAQUE).then(|| crate::blend_state(Blend::SourceOver));
                if let Ok((_, pipeline)) = compile(device, source, |shader| {
                    Self::pipeline_with_blend(device, &self.layout, shader, self.format, "vs", $name, blend)
                }) {
                    pipelines[$slot] = Some(pipeline);
                }
            }};
        }

        build!(PINNED_SLOT_RECT_OPAQUE, "opaque");
        build!(PINNED_SLOT_FLAT, "flat");
        build!(PINNED_SLOT_RECT_FAST, "round");
        build!(PINNED_SLOT_BORDER, "border");
        build!(PINNED_SLOT_IMAGE_FAST, "image");
        build!(PINNED_SLOT_GLYPH_ATLAS, "glyph");
        build!(PINNED_SLOT_LAYER, "layer");
        build!(PINNED_SLOT_GRADIENT, "gradient");
        build!(PINNED_SLOT_RADIAL, "radial");
        build!(PINNED_SLOT_SHADOW, "shadow");
        build!(PINNED_SLOT_TRIANGLE, "triangle");
        pipelines
    }
}
