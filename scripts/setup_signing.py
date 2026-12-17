"""Applies release signing to android/app/build.gradle(.kts) when android/key.properties exists.

Run after scripts/prepare_android.sh and after writing android/key.properties.
If key.properties is missing, the script does nothing (debug-signed build).
"""
from pathlib import Path
import re

root = Path(__file__).resolve().parent.parent
android_app = root / "android" / "app"
props_file = root / "android" / "key.properties"

if not props_file.exists():
    print("No android/key.properties found; keeping default signing.")
    raise SystemExit(0)

props = {}
for line in props_file.read_text(encoding="utf-8").splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1)
        props[k.strip()] = v.strip()

store_file = props.get("storeFile", "upload-keystore.jks")
store_password = props.get("storePassword", "")
key_alias = props.get("keyAlias", "")
key_password = props.get("keyPassword", "")

if not (store_password and key_alias and key_password):
    print("key.properties is incomplete; keeping default signing.")
    raise SystemExit(0)

for gradle_name in ("build.gradle.kts", "build.gradle"):
    gfile = android_app / gradle_name
    if not gfile.exists():
        continue
    text = gfile.read_text(encoding="utf-8")
    is_kts = gradle_name.endswith(".kts")

    if "signingConfigs" not in text:
        if is_kts:
            header = (
                'val keystoreProperties = java.util.Properties()\n'
                'val keystorePropertiesFile = rootProject.file("key.properties")\n'
                'if (keystorePropertiesFile.exists()) {\n'
                '    keystoreProperties.load(java.io.FileInputStream(keystorePropertiesFile))\n'
                '}\n\n'
            )
            signing_block = (
                '    signingConfigs {\n'
                '        create("release") {\n'
                f'            keyAlias = "{key_alias}"\n'
                f'            keyPassword = "{key_password}"\n'
                f'            storeFile = file("{store_file}")\n'
                f'            storePassword = "{store_password}"\n'
                '        }\n'
                '    }\n'
            )
        else:
            header = (
                'def keystoreProperties = new Properties()\n'
                'def keystorePropertiesFile = rootProject.file("key.properties")\n'
                'if (keystorePropertiesFile.exists()) {\n'
                '    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n'
                '}\n\n'
            )
            signing_block = (
                '    signingConfigs {\n'
                '        release {\n'
                f'            keyAlias "{key_alias}"\n'
                f'            keyPassword "{key_password}"\n'
                f'            storeFile file("{store_file}")\n'
                f'            storePassword "{store_password}"\n'
                '        }\n'
                '    }\n'
            )
        text = header + text
        text = re.sub(r"(android\s*\{)", "\\1\n" + signing_block, text, count=1)

    if is_kts:
        text = text.replace(
            "signingConfig = signingConfigs.getByName(\"debug\")",
            "signingConfig = signingConfigs.getByName(\"release\")",
        )
    else:
        text = text.replace(
            "signingConfig signingConfigs.debug",
            "signingConfig signingConfigs.release",
        )

    gfile.write_text(text, encoding="utf-8")
    print(f"Configured release signing in {gradle_name}")
