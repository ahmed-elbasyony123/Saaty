"""Applies release signing to android/app/build.gradle(.kts) when android/key.properties exists.

Run after scripts/prepare_android.sh and after writing android/key.properties.
If key.properties or the keystore file is missing, the script does nothing and the
build stays on the debug signing config. It never points the build to a release
signing config that was not created first.
"""
from pathlib import Path
import re
import sys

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

if not (android_app / store_file).exists():
    print(f"Keystore file android/app/{store_file} not found; keeping default signing.")
    raise SystemExit(0)


def build_imports(is_kts):
    """Kotlin DSL reserves `java` as a Gradle extension, so the imports are
    required at the very top of build.gradle.kts."""
    if not is_kts:
        return ''
    return 'import java.io.FileInputStream\nimport java.util.Properties\n'


def build_header(is_kts):
    if is_kts:
        return (
            'val keystoreProperties = Properties()\n'
            'val keystorePropertiesFile = rootProject.file("key.properties")\n'
            'if (keystorePropertiesFile.exists()) {\n'
            '    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n'
            '}\n\n'
        )
    return (
        'def keystoreProperties = new Properties()\n'
        'def keystorePropertiesFile = rootProject.file("key.properties")\n'
        'if (keystorePropertiesFile.exists()) {\n'
        '    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))\n'
        '}\n\n'
    )


def build_signing_block(is_kts):
    if is_kts:
        return (
            '    signingConfigs {\n'
            '        create("release") {\n'
            f'            keyAlias = "{key_alias}"\n'
            f'            keyPassword = "{key_password}"\n'
            f'            storeFile = file("{store_file}")\n'
            f'            storePassword = "{store_password}"\n'
            '        }\n'
            '    }\n\n'
        )
    return (
        '    signingConfigs {\n'
        '        release {\n'
        f'            keyAlias "{key_alias}"\n'
        f'            keyPassword "{key_password}"\n'
        f'            storeFile file("{store_file}")\n'
        f'            storePassword "{store_password}"\n'
        '        }\n'
        '    }\n\n'
    )


for gradle_name in ("build.gradle.kts", "build.gradle"):
    gfile = android_app / gradle_name
    if not gfile.exists():
        continue
    text = gfile.read_text(encoding="utf-8")
    is_kts = gradle_name.endswith(".kts")

    # The template already mentions signingConfigs.getByName("debug"), so look
    # for an actual signingConfigs { ... } block, not just the word.
    if re.search(r"signingConfigs\s*\{", text) is None:
        # Gradle requires the plugins {} block to come first, so put the
        # keystore properties right after it (not at the top of the file).
        # Add the imports at the very top (before plugins {}), but never
        # duplicate an import that is already there.
        imports = ''
        for imp in ("import java.io.FileInputStream", "import java.util.Properties"):
            if imp not in text:
                imports += imp + "\n"
        if imports:
            text = imports + text

        header = build_header(is_kts)
        plugins = re.search(r"plugins\s*\{[^}]*\}\s*\n?", text)
        if plugins:
            text = text[: plugins.end()] + "\n" + header + text[plugins.end():]
        else:
            text = header + text
        if is_kts:
            # Never use the java.* prefix inside the script body.
            text = text.replace(
                'keystoreProperties = java.util.Properties()',
                'keystoreProperties = Properties()',
            ).replace(
                'keystoreProperties.load(java.io.FileInputStream(',
                'keystoreProperties.load(FileInputStream(',
            )

        # Put signingConfigs { create("release") { ... } } inside android { ... }
        # and before buildTypes { ... } so getByName("release") always finds it.
        android_open = re.search(r"android\s*\{[^\n]*\n", text)
        if android_open is None:
            print(f"ERROR: no android {{ }} block found in {gradle_name}.", file=sys.stderr)
            raise SystemExit(1)
        build_types = re.search(r"\n[ \t]*buildTypes\s*\{", text[android_open.end():])
        if build_types:
            insert_at = android_open.end() + build_types.start() + 1
        else:
            insert_at = android_open.end()
        text = text[:insert_at] + build_signing_block(is_kts) + text[insert_at:]

    # Point the release build type at the release signing config, but only if
    # the block that creates it is really there.
    creates_release = (
        re.search(r'signingConfigs\s*\{[\s\S]*?create\("release"\)\s*\{', text) is not None
        if is_kts
        else re.search(r"signingConfigs\s*\{[\s\S]*?\brelease\s*\{", text) is not None
    )
    if not creates_release:
        print(
            f"ERROR: signingConfigs release block was not created in {gradle_name}; "
            "keeping debug signing.",
            file=sys.stderr,
        )
        raise SystemExit(1)

    if is_kts:
        text = text.replace(
            'signingConfig = signingConfigs.getByName("debug")',
            'signingConfig = signingConfigs.getByName("release")',
        )
        # Final check: create("release") must exist, and it must come before
        # the first getByName("release").
        created_at = text.find('create("release")')
        used_at = text.find('getByName("release")')
        if created_at == -1 or used_at == -1 or created_at > used_at:
            print(
                f"ERROR: release signing is not in valid order in {gradle_name} "
                f'(create("release") at {created_at}, getByName("release") at {used_at}).',
                file=sys.stderr,
            )
            raise SystemExit(1)
    else:
        text = text.replace(
            "signingConfig signingConfigs.debug",
            "signingConfig signingConfigs.release",
        )

    gfile.write_text(text, encoding="utf-8")
    print(f"Configured release signing in {gradle_name}")
