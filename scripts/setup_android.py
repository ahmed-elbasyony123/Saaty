"""Configures AndroidManifest, coreLibraryDesugaring, ProGuard/R8 safety, lint, Foreground Service, Overlay Check-in, Custom Sounds, and Home Widgets after `flutter create . --platforms=android`."""
from pathlib import Path
import re
import shutil

root = Path(__file__).resolve().parent.parent
cfg = root / "android_config"
android_app = root / "android" / "app"
android_main = android_app / "src" / "main"

# 1. Copy AndroidManifest.xml
shutil.copy2(cfg / "AndroidManifest.xml", android_main / "AndroidManifest.xml")
print("Updated AndroidManifest.xml")

# 2. Copy Home Widget XML resources, custom WAV sounds, & res/raw/keep.xml
layout_dir = android_main / "res" / "layout"
xml_dir = android_main / "res" / "xml"
raw_dir = android_main / "res" / "raw"
layout_dir.mkdir(parents=True, exist_ok=True)
xml_dir.mkdir(parents=True, exist_ok=True)
raw_dir.mkdir(parents=True, exist_ok=True)
drawable_dir = android_main / "res" / "drawable"
drawable_dir.mkdir(parents=True, exist_ok=True)
for d_file in sorted(cfg.glob("widget_*.xml")):
    shutil.copy2(d_file, drawable_dir / d_file.name)
for l_name in (
    "saaty_widget.xml",
    "saaty_streak_widget.xml",
    "saaty_streak_widget_compact.xml",
    "saaty_focus_widget.xml",
):
    shutil.copy2(cfg / l_name, layout_dir / l_name)
for x_name in ("saaty_widget_info.xml", "saaty_streak_widget_info.xml", "saaty_focus_widget_info.xml"):
    shutil.copy2(cfg / x_name, xml_dir / x_name)
for wav_file in sorted((root / "assets" / "sounds").glob("saaty_*.wav")):
    shutil.copy2(wav_file, raw_dir / wav_file.name)
shutil.copy2(cfg / "keep.xml", raw_dir / "keep.xml")
shutil.copy2(cfg / "proguard-rules.pro", android_app / "proguard-rules.pro")
print("Installed Home Widget XML, custom WAV notification sounds, keep.xml, and proguard-rules.pro")

# 3. Detect package name from MainActivity.kt and install Kotlin providers, Foreground Service & Overlay Check-in
kt_files = list((android_main / "kotlin").rglob("MainActivity.kt"))
if kt_files:
    main_kt = kt_files[0]
    kt_txt = main_kt.read_text(encoding="utf-8")
    m = re.search(r"^\s*package\s+([\w.]+)", kt_txt, re.M)
    pkg = m.group(1) if m else "com.saaty.app.saaty_journal"
    for prov in (
        "SaatyHomeWidgetProvider",
        "SaatyStreakWidgetProvider",
        "SaatyFocusWidgetProvider",
        "SaatyTimerForegroundService",
        "SaatyOverlayCheckinService",
        "SaatyOverlayReceiver",
    ):
        tmpl = (cfg / f"{prov}.kt.tmpl").read_text(encoding="utf-8")
        (main_kt.parent / f"{prov}.kt").write_text(
            tmpl.replace("__PACKAGE_NAME__", pkg), encoding="utf-8"
        )
    print(f"Installed 3 Android Home Widget providers + Timer Foreground Service + Overlay Check-in in package {pkg}")
    # Ensure MainActivity extends FlutterFragmentActivity for local_auth biometrics
    if "FlutterActivity" in kt_txt and "FlutterFragmentActivity" not in kt_txt:
        kt_txt = kt_txt.replace(
            "io.flutter.embedding.android.FlutterActivity",
            "io.flutter.embedding.android.FlutterFragmentActivity",
        )
        kt_txt = re.sub(
            r":\s*FlutterActivity\s*\(\s*\)",
            ": FlutterFragmentActivity()",
            kt_txt,
        )
        main_kt.write_text(kt_txt, encoding="utf-8")
        print("Updated MainActivity.kt to FlutterFragmentActivity for biometrics")
    # Inject Hard Mode + Foreground Timer + Overlay Check-in MethodChannel into MainActivity.kt
    kt_txt = main_kt.read_text(encoding="utf-8")
    if (
        "com.saaty.app/hard_mode" not in kt_txt
        or "isScreenOn" not in kt_txt
        or "setKeepScreenOn" not in kt_txt
        or "startForegroundTimer" not in kt_txt
        or "EXTRA_OVERTIME" not in kt_txt
        or "showOverlayCheckin" not in kt_txt
        or "getBatteryLevel" not in kt_txt
        or "isCharging" not in kt_txt
    ):
        kt_clean = f"""package {pkg}

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.BatteryManager
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {{
    private val hardModeChannel = "com.saaty.app/hard_mode"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, hardModeChannel)
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "startLockTask" -> {{
                        try {{
                            startLockTask()
                            result.success(true)
                        }} catch (e: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "stopLockTask" -> {{
                        try {{
                            stopLockTask()
                        }} catch (_: Exception) {{
                        }}
                        result.success(true)
                    }}
                    "isScreenOn" -> {{
                        try {{
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(pm.isInteractive)
                        }} catch (_: Exception) {{
                            result.success(true)
                        }}
                    }}
                    "getBatteryLevel" -> {{
                        try {{
                            val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                            val pct = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
                            result.success(if (pct in 0..100) pct else null)
                        }} catch (_: Exception) {{
                            result.success(null)
                        }}
                    }}
                    "isCharging" -> {{
                        try {{
                            val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
                            result.success(bm.isCharging)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "setKeepScreenOn" -> {{
                        try {{
                            val enabled = call.arguments as? Boolean ?: false
                            runOnUiThread {{
                                if (enabled) {{
                                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                                }} else {{
                                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                                }}
                            }}
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "startForegroundTimer" -> {{
                        try {{
                            val args = call.arguments as? Map<*, *>
                            val endTimeMs = (args?.get("endTimeMs") as? Number)?.toLong() ?: 0L
                            val totalSec = (args?.get("totalSec") as? Number)?.toInt() ?: 0
                            val title = args?.get("title") as? String ?: "🍅 جلسة تركيز جارية"
                            val body = args?.get("body") as? String ?: "المؤقت يعمل في الخلفية"
                            // With overtime on, the phase keeps running past
                            // its end and the notification counts up from the
                            // same instant instead of freezing at 00:00 (#112).
                            val overtime = args?.get("overtime") as? Boolean ?: false
                            val intent = Intent(this, SaatyTimerForegroundService::class.java).apply {{
                                action = SaatyTimerForegroundService.ACTION_START
                                putExtra(SaatyTimerForegroundService.EXTRA_END_TIME_MS, endTimeMs)
                                putExtra(SaatyTimerForegroundService.EXTRA_TOTAL_SEC, totalSec)
                                putExtra(SaatyTimerForegroundService.EXTRA_OVERTIME, overtime)
                                putExtra(SaatyTimerForegroundService.EXTRA_TITLE, title)
                                putExtra(SaatyTimerForegroundService.EXTRA_BODY, body)
                            }}
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                                startForegroundService(intent)
                            }} else {{
                                startService(intent)
                            }}
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "stopForegroundTimer" -> {{
                        try {{
                            stopService(Intent(this, SaatyTimerForegroundService::class.java))
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "canDrawOverlays" -> {{
                        try {{
                            val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                                Settings.canDrawOverlays(this)
                            }} else {{
                                true
                            }}
                            result.success(ok)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "requestOverlayPermission" -> {{
                        try {{
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {{
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName")
                                ).apply {{
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }}
                                startActivity(intent)
                            }}
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "showOverlayCheckin" -> {{
                        try {{
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {{
                                result.success(false)
                                return@setMethodCallHandler
                            }}
                            val args = call.arguments as? Map<*, *>
                            val hour = (args?.get("hour") as? Number)?.toInt() ?: 0
                            val prompt = args?.get("prompt") as? String
                                ?: "مرّت ساعة! قولي عملت إيه دلوقتي ⏱"
                            val intent = Intent(this, SaatyOverlayCheckinService::class.java).apply {{
                                putExtra(SaatyOverlayCheckinService.EXTRA_HOUR, hour)
                                putExtra(SaatyOverlayCheckinService.EXTRA_PROMPT, prompt)
                            }}
                            startService(intent)
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "scheduleOverlayCheckins" -> {{
                        try {{
                            val args = call.arguments as? Map<*, *>
                            val startHour = (args?.get("startHour") as? Number)?.toInt() ?: 8
                            val endHour = (args?.get("endHour") as? Number)?.toInt() ?: 23
                            val intervalHours = (args?.get("intervalHours") as? Number)?.toInt() ?: 1
                            SaatyOverlayReceiver.scheduleOverlayAlarms(
                                this,
                                startHour,
                                endHour,
                                intervalHours
                            )
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    "cancelOverlayCheckins" -> {{
                        try {{
                            SaatyOverlayReceiver.cancelOverlayAlarms(this)
                            result.success(true)
                        }} catch (_: Exception) {{
                            result.success(false)
                        }}
                    }}
                    else -> result.notImplemented()
                }}
            }}
    }}
}}
"""
        main_kt.write_text(kt_clean, encoding="utf-8")
        print("Injected Hard Mode + Foreground Timer + Overlay Check-in MethodChannel into MainActivity.kt")

# 4. Configure build.gradle(.kts): minSdk 23, desugar_jdk_libs 2.1.4, disable R8 shrinking on release, safe lint
for gradle_name in ("build.gradle.kts", "build.gradle"):
    gfile = android_app / gradle_name
    if not gfile.exists():
        continue
    text = gfile.read_text(encoding="utf-8")
    is_kts = gradle_name.endswith(".kts")

    if is_kts:
        text = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 23", text)
    else:
        text = re.sub(r"minSdk\s+flutter\.minSdkVersion", "minSdk 23", text)

    if "coreLibraryDesugaringEnabled" not in text and "isCoreLibraryDesugaringEnabled" not in text:
        if is_kts:
            text = re.sub(
                r"(compileOptions\s*\{)",
                "\\1\n        isCoreLibraryDesugaringEnabled = true",
                text,
                count=1,
            )
            if "dependencies {" in text:
                text = text.replace(
                    "dependencies {",
                    'dependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")',
                    1,
                )
            else:
                text += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
        else:
            text = re.sub(
                r"(compileOptions\s*\{)",
                "\\1\n        coreLibraryDesugaringEnabled true",
                text,
                count=1,
            )
            if "dependencies {" in text:
                text = text.replace(
                    "dependencies {",
                    "dependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'",
                    1,
                )
            else:
                text += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"

    # Prevent R8/ProGuard from stripping Gson/flutter_local_notifications/home_widget classes in release APK
    if "isMinifyEnabled" not in text and "minifyEnabled" not in text:
        if is_kts:
            text = re.sub(
                r"(release\s*\{)",
                '\\1\n            isMinifyEnabled = false\n            isShrinkResources = false\n            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
                text,
                count=1,
            )
        else:
            text = re.sub(
                r"(release\s*\{)",
                '\\1\n            minifyEnabled false\n            shrinkResources false\n            proguardFiles getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"',
                text,
                count=1,
            )

    if "checkReleaseBuilds" not in text:
        if is_kts:
            lint_block = "\\1\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }"
        else:
            lint_block = "\\1\n    lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }"
        text = re.sub(r"(android\s*\{)", lint_block, text, count=1)

    gfile.write_text(text, encoding="utf-8")
    print(f"Configured {gradle_name} (minSdk=23, desugar=2.1.4, R8-safe release, lint-safe)")
