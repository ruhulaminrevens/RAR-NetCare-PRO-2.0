"""Customize Flutter 3.50 platform templates without committing generated files."""

import math
from pathlib import Path
import shutil
import struct
import sys
import zlib

ROOT = Path(__file__).resolve().parents[1]


def edit(path, before, after):
    path = ROOT / path
    text = path.read_text(encoding="utf-8")
    if after in text:
        return
    if before not in text:
        raise RuntimeError(f"Unexpected Flutter template: {path}")
    path.write_text(text.replace(before, after, 1), encoding="utf-8")


def android():
    manifest = "android/app/src/main/AndroidManifest.xml"
    permissions = (
        "INTERNET", "ACCESS_NETWORK_STATE", "ACCESS_WIFI_STATE", "CHANGE_WIFI_STATE",
        "ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION", "READ_PHONE_STATE",
        "FOREGROUND_SERVICE", "FOREGROUND_SERVICE_SPECIAL_USE", "POST_NOTIFICATIONS",
        "RECEIVE_BOOT_COMPLETED",
    )
    declarations = [
        f'    <uses-permission android:name="android.permission.{permission}" />'
        for permission in permissions
    ]
    declarations.extend([
        '    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />',
        '    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />',
        '    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />',
        '    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />',
    ])
    current = (ROOT / manifest).read_text(encoding="utf-8")
    missing = [declaration for declaration in declarations if declaration not in current]
    if missing:
        edit(manifest, "    <application", "\n".join([*missing, "    <application"]))
    kotlin = ROOT / "android/app/src/main/kotlin/com/ruhulaminrevens/netcare_pro"
    for filename in ("MainActivity.kt", "RadioDiagnostics.kt", "LocalDiscovery.kt", "LiveMeterService.kt", "GoogleAccount.kt", "PlayUpdate.kt"):
        shutil.copyfile(ROOT / "tool/android" / filename, kotlin / filename)
    edit(manifest, 'android:label="netcare_pro"', 'android:label="RAR NetCare PRO"')
    # The live speed meter: an ongoing notification the user turns on in Settings.
    edit(manifest, "    </application>", """        <service
            android:name=".LiveMeterService"
            android:exported="false"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="Live network speed and daily data meter that the user turns on in Settings" />
        </service>
        <receiver android:name=".LiveMeterBoot" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>
    </application>""")
    edit(
        manifest,
        'android:icon="@mipmap/ic_launcher"',
        'android:icon="@drawable/netcare_icon"\n        android:allowBackup="false"\n        android:networkSecurityConfig="@xml/network_security_config"',
    )
    resources = ROOT / "android/app/src/main/res"
    (resources / "xml").mkdir(exist_ok=True)
    (resources / "drawable").mkdir(exist_ok=True)
    (resources / "xml/network_security_config.xml").write_text(
        """<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
        <domain includeSubdomains="false">127.0.0.1</domain>
    </domain-config>
</network-security-config>
""",
        encoding="utf-8",
    )
    (resources / "drawable/netcare_icon.xml").write_text(
        """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="#0B1019"
        android:pathData="M0,0h108v108h-108z" />
    <path android:strokeColor="#69EACA" android:strokeWidth="5"
        android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M24,54h12l8,-18l13,34l10,-22l6,6h11" />
</vector>
""",
        encoding="utf-8",
    )
    # A one-colour status bar icon for the meter, used before the first speed reading.
    (resources / "drawable/netcare_meter.xml").write_text(
        """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="24" android:viewportHeight="24">
    <path android:strokeColor="#FFFFFFFF" android:strokeWidth="2.2"
        android:strokeLineCap="round" android:strokeLineJoin="round"
        android:pathData="M3,12h3l2,-5l3.5,10l2.5,-6l1.5,1.5h5.5" />
</vector>
""",
        encoding="utf-8",
    )
    gradle = "android/app/build.gradle.kts"
    store_line = 'val releaseStore = System.getenv("NETCARE_ANDROID_KEYSTORE")'
    if store_line not in (ROOT / gradle).read_text(encoding="utf-8"):
        edit(gradle, "android {", '''val releaseStore = System.getenv("NETCARE_ANDROID_KEYSTORE")
android {
    signingConfigs {
        if (!releaseStore.isNullOrBlank()) {
            create("netcareRelease") {
                storeFile = file(releaseStore)
                storePassword = System.getenv("NETCARE_ANDROID_STORE_PASSWORD")
                keyAlias = System.getenv("NETCARE_ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("NETCARE_ANDROID_KEY_PASSWORD")
            }
        }
    }''')
    edit(
        gradle,
        store_line,
        store_line + '\nval qaBuild = releaseStore.isNullOrBlank() || System.getenv("NETCARE_ANDROID_FORCE_QA") == "1"',
    )
    old_signing = '''if (releaseStore.isNullOrBlank()) {
                applicationIdSuffix = ".qa"
                signingConfig = signingConfigs.getByName("debug")
            } else {
                signingConfig = signingConfigs.getByName("netcareRelease")
            }'''
    new_signing = '''if (qaBuild) applicationIdSuffix = ".qa"
            signingConfig = signingConfigs.getByName(
                if (releaseStore.isNullOrBlank()) "debug" else "netcareRelease"
            )'''
    # Sign in with Google through Android's Credential Manager, and Google
    # Play's in-app updates for copies installed from the Play Store.
    edit(gradle, 'flutter {\n    source = "../.."\n}\n', '''flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.credentials:credentials:1.5.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.5.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
    implementation("com.google.android.play:app-update:2.1.0")
}
''')
    source = (ROOT / gradle).read_text(encoding="utf-8")
    edit(gradle, old_signing if old_signing in source else
         'signingConfig = signingConfigs.getByName("debug")', new_signing)


def windows():
    edit("windows/runner/main.cpp", 'window.Create(L"netcare_pro"', 'window.Create(L"RAR NetCare PRO"')
    # One running copy: opening the app again brings the tray one forward.
    edit("windows/runner/main.cpp", '#include "flutter_window.h"\n',
         '#include "flutter_window.h"\n#include "netcare_tray.h"\n')
    edit("windows/runner/main.cpp",
         "  // Attach to console when present",
         "  if (NetcareAlreadyRunning()) {\n"
         "    return EXIT_SUCCESS;\n"
         "  }\n\n"
         "  // Attach to console when present")
    # Keep the window wide and tall enough for the phone layout, so text
    # never wraps one letter to a line when the window is dragged narrow.
    edit(
        "windows/runner/win32_window.cpp",
        "    case WM_ACTIVATE:\n",
        "    case WM_GETMINMAXINFO: {\n"
        "      if (NetcareTrayPanelMode()) break;\n"
        "      auto info = reinterpret_cast<MINMAXINFO*>(lparam);\n"
        "      const double scale = FlutterDesktopGetDpiForHWND(hwnd) / 96.0;\n"
        "      info->ptMinTrackSize.x = Scale(420, scale);\n"
        "      info->ptMinTrackSize.y = Scale(640, scale);\n"
        "      return 0;\n"
        "    }\n"
        "\n"
        "    case WM_ACTIVATE:\n",
    )
    edit("windows/runner/win32_window.cpp", '#include "resource.h"\n',
         '#include "resource.h"\n\nbool NetcareTrayPanelMode();\n')
    # The live speed meter in the notification area (show hidden icons).
    for filename in ("netcare_tray.h", "netcare_tray.cpp"):
        shutil.copyfile(ROOT / "tool/windows" / filename, ROOT / "windows/runner" / filename)
    edit("windows/runner/CMakeLists.txt", '  "flutter_window.cpp"\n',
         '  "flutter_window.cpp"\n  "netcare_tray.cpp"\n')
    window = "windows/runner/flutter_window.cpp"
    edit(window, '#include "flutter/generated_plugin_registrant.h"\n',
         '#include "flutter/generated_plugin_registrant.h"\n#include "netcare_tray.h"\n')
    edit(window, "  SetChildContent(flutter_controller_->view()->GetNativeWindow());\n",
         "  SetChildContent(flutter_controller_->view()->GetNativeWindow());\n"
         "  NetcareTrayAttach(flutter_controller_->engine(), GetHandle());\n")
    edit(window, "    this->Show();\n",
         "    if (!NetcareStartHidden()) {\n      this->Show();\n    }\n")
    edit(window, "void FlutterWindow::OnDestroy() {\n",
         "void FlutterWindow::OnDestroy() {\n  NetcareTrayDetach();\n")
    edit(window, "  switch (message) {\n    case WM_FONTCHANGE:",
         "  if (std::optional<LRESULT> tray =\n"
         "          NetcareTrayHandle(hwnd, message, wparam, lparam)) {\n"
         "    return *tray;\n"
         "  }\n\n"
         "  switch (message) {\n    case WM_FONTCHANGE:")
    # Encode a small PNG-backed ICO using the same colors and signal as the Android icon.
    points = [(14, 32), (21, 32), (26, 21), (34, 42), (40, 28), (44, 32), (50, 32)]

    def is_signal(x, y):
        for (x1, y1), (x2, y2) in zip(points, points[1:]):
            dx, dy = x2 - x1, y2 - y1
            pos = max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / (dx * dx + dy * dy)))
            if math.hypot(x - x1 - pos * dx, y - y1 - pos * dy) <= 1.65:
                return True
        return False

    raw = bytearray()
    for y in range(64):
        raw.append(0)
        for x in range(64):
            raw.extend((105, 234, 202, 255) if is_signal(x, y) else (11, 16, 25, 255))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 64, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )
    header = struct.pack("<HHHBBBBHHII", 0, 1, 1, 64, 64, 0, 0, 1, 32, len(png), 22)
    (ROOT / "windows/runner/resources/app_icon.ico").write_bytes(header + png)


if __name__ == "__main__":
    platform = sys.argv[1]
    if platform == "android":
        android()
    elif platform == "windows":
        windows()
    else:
        raise SystemExit(f"Unsupported platform: {platform}")
