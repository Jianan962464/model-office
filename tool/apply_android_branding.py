from pathlib import Path
import re

root = Path("android/app/src/main/res")
drawable = root / "drawable"
adaptive = root / "mipmap-anydpi-v26"
drawable.mkdir(parents=True, exist_ok=True)
adaptive.mkdir(parents=True, exist_ok=True)

foreground = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#FFFFFF"
        android:pathData="M28,29 C28,24.6 31.6,21 36,21 H72 C76.4,21 80,24.6 80,29 V55 C80,59.4 76.4,63 72,63 H56 L43,75 V63 H36 C31.6,63 28,59.4 28,55 Z"/>
    <path android:fillColor="#477DE8"
        android:pathData="M39,35 H69 V41 H39 Z M39,46 H62 V52 H39 Z"/>
    <path android:fillColor="#BFD2FF"
        android:pathData="M48,69 H75 C79.4,69 83,65.4 83,61 V56 H89 V72 C89,76.4 85.4,80 81,80 H66 L55,89 V80 H48 C43.6,80 40,76.4 40,72 V68 Z"/>
</vector>
"""
(drawable / "ic_model_office_foreground.xml").write_text(foreground, encoding="utf-8")

adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/model_office_icon_background"/>
    <foreground android:drawable="@drawable/ic_model_office_foreground"/>
    <monochrome android:drawable="@drawable/ic_model_office_foreground"/>
</adaptive-icon>
"""
for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
    (adaptive / name).write_text(adaptive_xml, encoding="utf-8")

values = root / "values"
values.mkdir(parents=True, exist_ok=True)
(values / "model_office_icon_colors.xml").write_text(
    """<?xml version="1.0" encoding="utf-8"?>
<resources><color name="model_office_icon_background">#17243A</color></resources>
""",
    encoding="utf-8",
)

manifest = Path("android/app/src/main/AndroidManifest.xml")
if manifest.exists():
    manifest_text = manifest.read_text(encoding="utf-8")
    manifest_text = re.sub(r'android:label="[^"]+"', 'android:label="Model Office"', manifest_text, count=1)
    if "android.permission.INTERNET" not in manifest_text:
        manifest_text = re.sub(
            r'(<manifest\b[^>]*>)',
            r'\1\n    <uses-permission android:name="android.permission.INTERNET"/>',
            manifest_text,
            count=1,
        )
    manifest.write_text(manifest_text, encoding="utf-8")

print("Model Office launcher branding applied.")
