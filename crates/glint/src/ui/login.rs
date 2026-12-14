//! Sign-in screen: animated Bayer-dithered aurora backdrop (`field.wgsl`), crisp Glint emblem,
//! and a clear three-step Yandex OAuth sign-in card with live token detection.

use std::sync::OnceLock;

use rune::{Align, Cursor, El, Shape, TextStyle, Transition, Tx, canvas, col, el, icon, row, text_input};

use super::icons;
use super::kit::{self, GlowPress as _, Hover as _, label};
use crate::app::State;
use crate::fx::Glass;
use crate::i18n::{Lang, S};
use crate::mark;
use crate::theme::{self as th, veil};

fn brand_mark(side: f32) -> El {
    struct CachedMark {
        pebble: Vec<[f32; 2]>,
        glint: Vec<[f32; 2]>,
        bounds: [f32; 4],
    }
    static MARK: OnceLock<CachedMark> = OnceLock::new();
    let m = MARK.get_or_init(|| {
        let pebble = mark::pebble(128);
        let (top, bottom) = pebble.iter().fold((f32::MAX, f32::MIN), |(a, b), pt| (a.min(pt[1]), b.max(pt[1])));
        let (left, right) = pebble.iter().fold((f32::MAX, f32::MIN), |(a, b), pt| (a.min(pt[0]), b.max(pt[0])));
        CachedMark { pebble, glint: mark::glint(128), bounds: [top, bottom, left, right] }
    });
    let [top, bottom, left, right] = m.bounds;
    let span = (bottom - top).max(right - left).max(1.0);
    let scale = (side * 0.86) / span;
    let mid = [(left + right) * 0.5, (top + bottom) * 0.5];
    let c = side * 0.5;
    let map = |pts: &[[f32; 2]]| pts.iter().map(|[x, y]| [c + (x - mid[0]) * scale, c + (y - mid[1]) * scale]).collect::<Vec<_>>();
    let fg = th::solid();
    let hole = th::on_solid();
    let shape = Shape::new().fill(map(&m.pebble), fg).fill(map(&m.glint), hole).view_box(side, side);
    canvas(shape).w(side).h(side).transition(Transition::none())
}

pub fn page(s: &State) -> El {
    let p = s.pal();
    let lang = s.lang;
    let busy = s.login.busy;
    let w = s.win_w.get().max(320.0);
    let mobile = kit::is_mobile();
    let light = th::light();
    let card_w = if mobile { (w - 32.0).clamp(280.0, 420.0) } else { 448.0 };
    let token_valid = ym_api::auth::extract_token(&s.login.token.text).is_some();
    let has_input = !s.login.token.text.trim().is_empty();

    let mut field = text_input(&s.login.token, th::BODY)
        .key("token")
        .single_line()
        .grow(1.0)
        .min_w(0.0)
        .color(th::text())
        .placeholder(S::TokenHint.get(lang), th::text3())
        .caret(s.caret_color(s.login.token.focused, p.accent), p.accent.alpha(0.30))
        .on_edit(|s: &mut State| &mut s.login.token)
        .on_submit(|s: &mut State, _tx: &mut Tx| s.submit_token());
    if !s.login.reveal {
        field = field.secure();
    }

    let field_border = if token_valid {
        th::rgb(0x3dd27f).alpha(0.55)
    } else if s.login.error.is_some() {
        th::rgb(0xff6b5e).alpha(0.55)
    } else {
        th::glass_border()
    };

    let input_h = if mobile { 46.0 } else { 44.0 };
    let input_r = 14.0;
    let input = row()
        .key("token-field")
        .w_full()
        .h(input_h)
        .pl(14.0)
        .pr(6.0)
        .items_center()
        .radius(input_r)
        .continuous_corners()
        .clip_rounded(input_r)
        .fill(th::glass_fill())
        .border(1.0, field_border)
        .child(field.mr(4.0))
        .child(
            kit::ibtn("paste-token", &icons::PASTE, 16.0, 32.0, th::text2(), S::Paste.get(lang)).on_press(|_s: &mut State, tx: &mut Tx| {
                tx.read_clipboard(|s: &mut State, content, _| {
                    let pasted = content.text().trim();
                    if !pasted.is_empty() {
                        s.login.token = rune::TextEdit::new(pasted);
                        s.login.token.set_secure(!s.login.reveal);
                        s.login.error = None;
                    }
                });
            }),
        )
        .child(
            kit::ibtn(
                "reveal",
                if s.login.reveal { &icons::EYE_OFF } else { &icons::EYE },
                16.0,
                32.0,
                if s.login.reveal { th::text() } else { th::text3() },
                if s.login.reveal { S::HideToken.get(lang) } else { S::ShowToken.get(lang) },
            )
            .on_press(|s: &mut State| {
                s.login.reveal = !s.login.reveal;
                s.login.token.set_secure(!s.login.reveal);
            }),
        );

    let step_badge = |n: &str, done: bool| {
        let bg = if done { th::rgb(0x3dd27f).alpha(0.18) } else { veil(if light { 0.08 } else { 0.10 }) };
        let fg = if done { th::rgb(0x3dd27f) } else { th::text2() };
        row()
            .w(22.0)
            .h(22.0)
            .radius(11.0)
            .center()
            .fill(bg)
            .child(if done {
                icon(&icons::CHECK, 12.0).color(fg)
            } else {
                label(n.to_owned(), TextStyle::new(11.5, 700.0).family(th::SANS).lh(14.0), fg)
            })
    };

    let step_row = |n: &str, title: &str, done: bool, extra: Option<El>| {
        let mut content = col()
            .grow(1.0)
            .min_w(0.0)
            .gap(8.0)
            .child(label(title.to_owned(), TextStyle::new(13.5, 520.0).family(th::SANS).lh(19.0), th::text().alpha(0.90)).wrap().w_full());
        if let Some(ex) = extra {
            content = content.child(ex);
        }
        row().w_full().gap(12.0).items_start().child(step_badge(n, done)).child(content)
    };

    let open_actions = row()
        .w_full()
        .gap(8.0)
        .items_center()
        .child(
            row()
                .key("open-yandex")
                .role("button")
                .label(S::OpenYandex.get(lang))
                .grow(1.0)
                .min_w(0.0)
                .h(40.0)
                .px(14.0)
                .gap(8.0)
                .radius(13.0)
                .continuous_corners()
                .center()
                .cursor(Cursor::Pointer)
                .fill(th::glass_fill())
                .hov(th::glass_hover())
                .press(th::glass_press())
                .border(1.0, th::glass_border())
                .glow_press(13.0)
                .on_press(|_s: &mut State, tx: &mut Tx| {
                    let _ = tx.open_url(&ym_api::auth::authorize_url());
                })
                .child(icon(&icons::EXTERNAL, 15.0).color(th::text()))
                .child(label(S::OpenYandex.get(lang).to_owned(), th::BODY_M, th::text()).truncate()),
        )
        .child(
            row()
                .key("copy-yandex")
                .role("button")
                .label(S::CopyLoginLink.get(lang))
                .help(S::CopyLoginLink.get(lang))
                .w(40.0)
                .h(40.0)
                .radius(13.0)
                .continuous_corners()
                .center()
                .cursor(Cursor::Pointer)
                .fill(th::glass_fill())
                .hov(th::glass_hover())
                .press(th::glass_press())
                .border(1.0, th::glass_border())
                .glow_press(13.0)
                .on_press(|s: &mut State, tx: &mut Tx| {
                    tx.copy(ym_api::auth::authorize_url());
                    let text = s.tr(S::LinkCopied);
                    s.toast(text);
                })
                .child(icon(&icons::COPY, 15.5).color(th::text2())),
        );

    let url_hint = col()
        .w_full()
        .gap(5.0)
        .child(label(S::LoginStep2Note.get(lang).to_owned(), th::SMALL, th::text3()).wrap().w_full())
        .child(
            row()
                .w_full()
                .h(30.0)
                .px(10.0)
                .gap(6.0)
                .radius(9.0)
                .items_center()
                .fill(veil(if light { 0.05 } else { 0.06 }))
                .border(1.0, veil(if light { 0.06 } else { 0.07 }))
                .child(icon(&icons::LOCK, 11.5).color(th::text3()))
                .child(
                    label(
                        "music.yandex.ru/#access_token=y0_AgA...",
                        th::MONO,
                        th::text2(),
                    )
                    .truncate()
                    .min_w(0.0),
                ),
        );

    let mut step3_body = col().w_full().gap(8.0).child(input);
    if token_valid {
        step3_body = step3_body.child(
            row()
                .key("login-token-ok")
                .gap(6.0)
                .items_center()
                .child(icon(&icons::CHECK, 13.0).color(th::rgb(0x3dd27f)))
                .child(label(S::TokenReady.get(lang).to_owned(), th::SMALL, th::rgb(0x3dd27f))),
        );
    } else if let Some(e) = s.login.error {
        step3_body = step3_body.child(
            label(e.get(lang), th::SMALL, th::rgb(0xff6b5e))
                .key("login-err")
                .transition(kit::pop_in(0.96, -4.0, th::RISE))
                .wrap()
                .w_full(),
        );
    }

    let can_submit = !busy && has_input;
    let submit_btn = row()
        .key("sign-in")
        .role("button")
        .label(S::SignIn.get(lang))
        .w_full()
        .h(if mobile { 46.0 } else { 44.0 })
        .radius(14.0)
        .continuous_corners()
        .center()
        .cursor(if can_submit { Cursor::Pointer } else { Cursor::Default })
        .fill(th::solid())
        .hov(th::solid().alpha(0.90))
        .press(th::solid().alpha(0.80))
        .opacity(if busy { 0.60 } else if has_input { 1.0 } else { 0.42 })
        .glow_press_solid(14.0)
        .on_press(|s: &mut State| {
            if !s.login.busy {
                s.submit_token();
            }
        })
        .child(label(if busy { S::SigningIn.get(lang) } else { S::SignIn.get(lang) }.to_owned(), th::BODY_M, th::on_solid()));

    let card_r = if mobile { 26.0 } else { 28.0 };
    let card_tr = Transition::asymmetric(Transition::offset(0.0, 14.0), Transition::none()).springs(th::PAGE_IN);
    let card = col()
        .key("login-card")
        .w(card_w)
        .padding(if mobile { 20.0 } else { 24.0 })
        .gap(18.0)
        .radius(card_r)
        .continuous_corners()
        .shadow(0.0, 28.0, th::rgba(0x000000, if light { 0.14 } else { 0.52 }))
        .transition(card_tr)
        .child(kit::glass(Glass::Card, card_r))
        .child(step_row("1", S::LoginStep1.get(lang), token_valid, Some(open_actions)))
        .child(el().w_full().h(1.0).fill(th::hairline()))
        .child(step_row("2", S::LoginStep2.get(lang), token_valid, Some(url_hint)))
        .child(el().w_full().h(1.0).fill(th::hairline()))
        .child(step_row("3", S::LoginStep3.get(lang), token_valid, Some(step3_body)))
        .child(submit_btn);

    let brand = col()
        .key("login-brand")
        .w(card_w)
        .items_center()
        .gap(10.0)
        .child(brand_mark(if mobile { 44.0 } else { 50.0 }))
        .child(
            col()
                .items_center()
                .gap(4.0)
                .child(label(S::Welcome.get(lang).to_owned(), TextStyle::new(if mobile { 24.0 } else { 28.0 }, 780.0).family(th::SANS).tracking(-0.55).lh(if mobile { 28.0 } else { 32.0 }), th::text()).align(Align::Center))
                .child(label(S::LoginLead.get(lang).to_owned(), th::SMALL, th::text2()).align(Align::Center)),
        );

    let privacy = row()
        .key("login-privacy")
        .max_w(card_w - 16.0)
        .gap(7.0)
        .items_center()
        .justify_center()
        .child(icon(&icons::LOCK, 13.0).color(th::text3()))
        .child(
            label(
                if cfg!(windows) { S::PrivacyNote } else { S::PrivacyNoteFile }.get(lang).to_owned(),
                TextStyle::new(12.0, 440.0).family(th::SANS).lh(16.0),
                th::text3(),
            )
            .wrap()
            .max_w(card_w - 52.0)
            .min_w(0.0),
        );

    let next_lang = if lang == Lang::Ru { Lang::En } else { Lang::Ru };
    let lang_label = if lang == Lang::Ru { "English" } else { "Русский" };
    let lang_pill = row()
        .key("login-lang")
        .role("button")
        .label(lang_label)
        .h(28.0)
        .px(12.0)
        .radius(14.0)
        .center()
        .cursor(Cursor::Pointer)
        .fill(th::chip_fill(0.75))
        .hov(th::chip_hover())
        .border(1.0, th::chip_border(0.75))
        .glow_press(14.0)
        .on_press(move |s: &mut State| s.set_lang(next_lang))
        .child(label(lang_label.to_owned(), TextStyle::new(12.0, 540.0).family(th::SANS).lh(15.0), th::text2()));

    let center_col = col()
        .key("login-stack")
        .w(card_w)
        .gap(if mobile { 16.0 } else { 20.0 })
        .items_center()
        .child(kit::rise(brand, 0))
        .child(card)
        .child(privacy)
        .child(lang_pill);

    let scroll_wrap = col()
        .key("login-scroll")
        .absolute(0.0, 0.0)
        .w_full()
        .h_full()
        .scroll(rune::ScrollSpec { stick_bottom: false })
        .transition(Transition::none())
        .child(
            col()
                .w_full()
                .min_h(s.win_size.get()[1].max(560.0))
                .pt(kit::safe_top() + 44.0)
                .pb(kit::safe_bottom().max(kit::keyboard_inset()) + 32.0)
                .px(16.0)
                .center()
                .cursor(Cursor::Default)
                .child(center_col),
        );

    el().key("login")
        .absolute(0.0, 0.0)
        .w_full()
        .h_full()
        .transition(Transition::none())
        .child(scroll_wrap)
}
