"""Build an Android release with a private copy of Glint's pinned Rune."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OVERLAY = ROOT / "packaging/android/rune"
URL = "https://github.com/anomalyco/rune"
REV = "ff1cd22d94dcc4efc7e9bbd4af41167fc173825d"


def prepare_renderer(rune):
    src = rune / "crates/rune-render/src"
    shutil.copyfile(OVERLAY / "android.rs", src / "variant/android.rs")
    dst = src / "android"
    dst.mkdir()

    def shader(name):
        return (OVERLAY / (name + ".wgsl")).read_text(encoding="utf-8") + "\n"

    # Retain Rune's write-only opaque pipeline and full clip decoder for complex shapes.
    shutil.copyfile(src / "shaders/rect_opaque.wgsl", dst / "opaque.wgsl")
    inputs = shader("inputs")
    full = inputs + shader("vertex") + (src / "shaders/clip.wgsl").read_text(encoding="utf-8") + "\n"
    fast = inputs + shader("fade")
    for name in ("round", "image", "glyph", "border"):
        (dst / (name + ".wgsl")).write_text(fast + shader(name), encoding="utf-8")
    (dst / "flat.wgsl").write_text(inputs + shader("flat"), encoding="utf-8")
    for name in ("layer", "gradient", "radial", "shadow", "triangle"):
        (dst / (name + ".wgsl")).write_text(full + shader(name), encoding="utf-8")


def stage_glint(app, rune):
    # Keep the original manifest, lock file and shared Cargo checkout untouched.
    tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    for name in tracked.decode("utf-8").split("\0"):
        if name:
            dest = app / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, dest)
    manifest = app / "Cargo.toml"
    source = manifest.read_text(encoding="utf-8")
    pin = f'git = "{URL}", rev = "{REV}"'

    def local(match):
        name = match[1]
        folder = "vendor" if name in {"wgpu", "wgpu-hal", "naga", "parley_engine"} else "crates"
        path = rune / folder / name
        if not (path / "Cargo.toml").is_file():
            raise FileNotFoundError(path)
        return f'{name} = {{ path = "../rune/{folder}/{name}"'

    source, count = re.subn(r"^([\w-]+) = \{ " + re.escape(pin), local, source, flags=re.M)
    if count != 10 or URL in source:
        raise RuntimeError("Rune dependencies changed. Rebase the Android patches first.")
    manifest.write_text(source, encoding="utf-8")


def main():
    target = ROOT / "target"
    target.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="android-build-", dir=target) as tmp:
        rune, app = Path(tmp) / "rune", Path(tmp) / "glint"
        subprocess.run(["git", "init", "--quiet", rune], check=True)
        subprocess.run(["git", "fetch", "--depth=1", URL, REV], cwd=rune, check=True)
        subprocess.run(["git", "-c", "core.autocrlf=false", "checkout", "--detach", REV], cwd=rune, check=True)
        for patch in sorted(OVERLAY.glob("*.patch")):
            subprocess.run(["git", "apply", patch], cwd=rune, check=True)
        trackpad = (rune / "crates/rune/src/runtime/scroll/trackpad.rs").read_text(encoding="utf-8")
        if "record_touch" not in trackpad or "estimate(now, 0.100, 0.010)" not in trackpad:
            raise RuntimeError("The Android touch patch did not land in the Rune checkout.")
        prepare_renderer(rune)
        stage_glint(app, rune)
        subprocess.run(
            ["rune", "android", "build", "--manifest-path", "crates/glint/Cargo.toml",
             "--release", *sys.argv[1:]],
            cwd=app, env={**os.environ, "CARGO_TARGET_DIR": str(target)}, check=True,
        )


if __name__ == "__main__":
    main()
