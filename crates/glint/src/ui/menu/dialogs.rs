//! Confirmation and text-input dialogs (batch downloads, download deletion, playlist naming/deletion).

use rune::{Cursor, El, col, icon, row};

use crate::app::State;
use crate::i18n::S;
use crate::store::QualityPref;
use crate::theme as th;
use crate::ui::{
    icons,
    kit::{self, GlowPress as _, Hover as _, label},
    np_icons,
};

pub fn download_confirm(s: &State, w: f32, _h: f32) -> El {
    let tracks = s.download_confirm.as_deref().unwrap_or(&[]);
    let count = tracks.len();
    let total_secs: u64 = tracks.iter().map(|t| t.duration_ms.unwrap_or(195_000) / 1000).sum();
    let lang = s.lang;

    let summary_text = if total_secs > 0 {
        format!("{} · {}", lang.tracks(count), lang.duration(total_secs))
    } else {
        lang.tracks(count)
    };
    let summary = label(summary_text, th::SMALL, th::text2());

    let quality_section = col()
        .key("download-quality-section")
        .w_full()
        .gap(8.0)
        .child(label(S::DownloadQuality.get(lang), th::LABEL, th::text3()).pl(2.0))
        .child(download_quality_choice(s, total_secs));

    kit::dialog_head(
        "download-confirm",
        w,
        S::DownloadConfirm.get(lang),
        Some(summary),
        vec![quality_section],
        vec![
            kit::btn_modal_cancel("download-cancel", S::Cancel.get(lang)).on_press(|s: &mut State| s.cancel_download()),
            kit::btn_modal_primary("download-accept", S::Download.get(lang), Some(&icons::DOWNLOAD)).on_press(|s: &mut State| s.confirm_download()),
        ],
        State::cancel_download,
    )
}

/// Quality for this batch only. Minimalist list matching the playback quality popover.
fn download_quality_choice(s: &State, total_secs: u64) -> El {
    let lang = s.lang;
    let mut choice = col()
        .key("download-quality")
        .w_full()
        .gap(4.0);
    for (quality, desc, kbps) in [
        (QualityPref::Saver, S::QualitySaverDesc, 64_u64),
        (QualityPref::Balanced, S::QualityBalancedDesc, 192_u64),
        (QualityPref::Best, S::QualityBestDesc, 680_u64),
    ] {
        let on = s.download_quality == quality;
        let title = np_icons::quality_label(quality).get(lang);
        let approx_bytes = total_secs.saturating_mul(kbps * 1000 / 8);
        let size_el = (total_secs > 0).then(|| label(lang.approx_size(approx_bytes), th::MONO, if on { th::text2() } else { th::text3() }));
        let check = row().w(16.0).h_full().center().children(on.then(|| icon(&icons::CHECK, 14.0).color(th::text())));
        let text_col = col()
            .grow(1.0)
            .min_w(0.0)
            .gap(1.0)
            .child(label(title, if on { th::BODY_M } else { th::BODY }, if on { th::text() } else { th::text2() }).truncate())
            .child(label(desc.get(lang), th::SMALL, th::text3()).truncate());

        let item = row()
            .key(format!("download-q-{quality:?}"))
            .role("radio")
            .label(title)
            .checked(on)
            .w_full()
            .h(52.0)
            .pl(14.0)
            .pr(12.0)
            .gap(10.0)
            .radius(12.0)
            .continuous_corners()
            .items_center()
            .cursor(Cursor::Pointer)
            .fill(if on { th::block_raised() } else { th::block_fill() })
            .border(1.0, if on { th::glass_border_strong() } else { th::block_border() })
            .hov(th::glass_hover())
            .glow_press(12.0)
            .on_press(move |s: &mut State| s.download_quality = quality)
            .child(text_col)
            .children(size_el)
            .child(check);
        choice = choice.child(item);
    }
    choice
}

pub fn delete_download_confirm(s: &State, w: f32, _h: f32) -> El {
    let lang = s.lang;
    let batch = s.delete_download_confirm.as_ref().is_some_and(|tracks| tracks.len() > 1);
    let title = if batch { S::DeleteDownloadsConfirm } else { S::DeleteDownloadConfirm };
    let verb = match lang {
        crate::i18n::Lang::Ru => "Удалить",
        crate::i18n::Lang::En => "Delete",
    };
    kit::dialog(
        "delete-download-confirm",
        w,
        title.get(lang),
        vec![],
        vec![
            kit::btn_modal_cancel("delete-download-cancel", S::Cancel.get(lang)).on_press(|s: &mut State| s.cancel_delete_download()),
            kit::btn_modal_danger("delete-download-accept", verb, Some(&icons::TRASH)).on_press(|s: &mut State| s.confirm_delete_download()),
        ],
        State::cancel_delete_download,
    )
}

pub fn name_dialog(s: &State, w: f32) -> El {
    let lang = s.lang;
    let creating = matches!(s.name_dialog, Some(crate::playlists::NamePurpose::Create { .. }));
    let (title, action) = if creating { (S::NewPlaylist, S::Create) } else { (S::RenamePlaylist, S::Save) };
    let p = s.pal();
    let input_style = if kit::is_mobile() {
        rune::TextStyle::new(16.0, 480.0).family(th::SANS).lh(22.0)
    } else {
        th::BODY
    };
    let field = rune::text_input(&s.name_edit, input_style)
        .key("name-field")
        .single_line()
        .grow(1.0)
        .min_w(0.0)
        .label(S::PlaylistName.get(lang))
        .color(th::text())
        .placeholder(S::PlaylistName.get(lang), th::text3())
        .caret(s.caret_color(s.name_edit.focused, p.accent), p.accent.alpha(0.30))
        .on_edit(|s: &mut State| &mut s.name_edit)
        .on_submit(|s: &mut State, _tx: &mut rune::Tx| s.submit_name());
    let empty = s.name_edit.text.trim().is_empty();
    kit::dialog(
        "name-dialog",
        w,
        title.get(lang),
        vec![
            kit::field_surface(row().key("name-field-box").w_full().h(kit::btn_h()).px(14.0).items_center().clip_rounded(kit::FIELD_R))
                .child(row().grow(1.0).min_w(0.0).h_full().items_center().clip_rounded(0.0).child(field)),
        ],
        vec![
            kit::btn_modal_cancel("name-cancel", S::Cancel.get(lang)).on_press(|s: &mut State| s.close_name_dialog()),
            kit::btn_modal_primary("name-accept", action.get(lang), None).opacity(if empty { 0.45 } else { 1.0 }).on_press(|s: &mut State| s.submit_name()),
        ],
        State::close_name_dialog,
    )
}

pub fn delete_playlist_confirm(s: &State, w: f32) -> El {
    let lang = s.lang;
    let verb = match lang {
        crate::i18n::Lang::Ru => "Удалить",
        crate::i18n::Lang::En => "Delete",
    };
    let title = match lang {
        crate::i18n::Lang::Ru => "Удалить плейлист?",
        crate::i18n::Lang::En => "Delete playlist?",
    };
    kit::dialog(
        "delete-playlist",
        w,
        title,
        vec![],
        vec![
            kit::btn_modal_cancel("delete-playlist-cancel", S::Cancel.get(lang)).on_press(|s: &mut State| s.delete_playlist_confirm = None),
            kit::btn_modal_danger("delete-playlist-accept", verb, Some(&icons::TRASH)).on_press(|s: &mut State| s.delete_playlist()),
        ],
        |s| s.delete_playlist_confirm = None,
    )
}
