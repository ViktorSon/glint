//! Haptic feedback bridge: queues native `rune::Haptic` requests (macOS Force Touch trackpad)
//! and triggers the Android Activity vibrator when running on Android.

use std::sync::Mutex;

use rune::{Haptic, ImpactStrength, Tx};

static PENDING: Mutex<Option<Haptic>> = Mutex::new(None);

fn queue(h: Haptic) {
    if let Ok(mut p) = PENDING.lock() {
        *p = Some(h);
    }
}

/// Flushes any haptic requested during the frame to RUNE's native haptic pipeline (`Tx::haptic`).
pub fn drain_to(tx: &mut Tx) {
    if let Ok(mut p) = PENDING.lock()
        && let Some(h) = p.take()
    {
        tx.haptic(h);
    }
}

/// Subtle detent tick for scrolling through wheel/arc items.
#[inline]
pub fn tick() {
    queue(Haptic::Selection);
    vibrate(14, 150);
}

/// Crisp medium confirmation for toggles (play/pause, like, sleep timer).
#[inline]
pub fn light() {
    queue(Haptic::Impact(ImpactStrength::Light));
    vibrate(22, 195);
}

/// Firm medium-strong feedback for track swipe / skip switches.
#[inline]
pub fn medium() {
    queue(Haptic::Impact(ImpactStrength::Medium));
    vibrate(32, 240);
}

/// Strong tactile thump for primary My Wave / Collection wave launches.
#[inline]
pub fn heavy() {
    queue(Haptic::Impact(ImpactStrength::Heavy));
    vibrate(46, 255);
}

#[cfg(target_os = "android")]
fn vibrate(duration_ms: i32, amplitude: i32) {
    use std::ffi::c_void;
    use std::os::raw::c_char;

    let ctx = ndk_context::android_context();
    let vm = ctx.vm().cast::<jni_sys::JavaVM>();
    let app = ctx.context() as jni_sys::jobject;
    if vm.is_null() || app.is_null() {
        return;
    }
    // SAFETY: `vm` and `app` come from `ndk_context::android_context()` initialized by `GlintApp`.
    unsafe {
        let Some(get_env) = (**vm).GetEnv else { return };
        let mut env_ptr: *mut c_void = std::ptr::null_mut();
        let mut attached = false;
        let status = get_env(vm, &mut env_ptr, jni_sys::JNI_VERSION_1_6);
        if status == jni_sys::JNI_EDETACHED {
            let Some(attach) = (**vm).AttachCurrentThread else { return };
            if attach(vm, &mut env_ptr, std::ptr::null_mut()) != jni_sys::JNI_OK {
                return;
            }
            attached = true;
        } else if status != jni_sys::JNI_OK {
            return;
        }
        let env = env_ptr.cast::<jni_sys::JNIEnv>();
        if !env.is_null()
            && let Some(get_cls) = (**env).GetObjectClass
            && let Some(get_mid) = (**env).GetMethodID
            && let Some(call_void) = (**env).CallVoidMethod
        {
            let cls = get_cls(env, app);
            if !cls.is_null() {
                let mid = get_mid(env, cls, b"haptic\0".as_ptr().cast::<c_char>(), b"(II)V\0".as_ptr().cast::<c_char>());
                if !mid.is_null() {
                    call_void(env, app, mid, duration_ms as jni_sys::jint, amplitude as jni_sys::jint);
                }
                if let Some(exc_check) = (**env).ExceptionCheck
                    && exc_check(env) != 0
                    && let Some(exc_clear) = (**env).ExceptionClear
                {
                    exc_clear(env);
                }
                if let Some(del_local) = (**env).DeleteLocalRef {
                    del_local(env, cls as jni_sys::jobject);
                }
            }
        }
        if attached && let Some(detach) = (**vm).DetachCurrentThread {
            let _ = detach(vm);
        }
    }
}

#[cfg(not(target_os = "android"))]
#[inline]
fn vibrate(_duration_ms: i32, _amplitude: i32) {}
