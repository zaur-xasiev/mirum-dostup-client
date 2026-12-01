#!/usr/bin/env bash
# Мирум: сборка для Mac (Apple Silicon) на своём компьютере, без Homebrew.
#   client/build/build-mac.sh [папка сборки, по умолчанию ~/build/mirum]
# Нужно заранее (всё в папке сборки, см. README.md):
#   tools/flutter (3.44.9), tools/vcpkg (коммит из flutter-build.yml), tools/nasm-2.16.03,
#   tools/pkgconf (pkg-config), tools/gems (CocoaPods 1.15.2), Rust 1.81 и 1.75 (rustup),
#   flutter_rust_bridge_codegen 1.80.1 и cargo-expand 1.0.95.
# Сервер и ключ берутся из файла $MIRUM_ENV (по умолчанию ~/Ключи/mirum-udalennyj-dostup.env) и не печатаются.
set -euo pipefail
B="${1:-$HOME/build/mirum}"
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$B/rustdesk"
MIN_MACOS=12.3
source "$B/env.sh"

# 1. Чистые исходники RustDesk 1.5.3
if [ ! -d "$SRC/.git" ]; then
  git clone -q --depth 1 --branch 1.5.3 https://github.com/rustdesk/rustdesk.git "$SRC"
  git -C "$SRC" submodule update --init --depth 1 -q
fi
cd "$SRC"

# 2. Правки Flutter 3.44 из их CI (скрипт написан под GNU sed: подставляем совместимую обёртку)
SHIM="$(mktemp -d)"; cat > "$SHIM/sed" <<'S'
#!/bin/bash
if [ "$1" = "-i" ]; then shift; exec /usr/bin/sed -i '' "$@"; fi
exec /usr/bin/sed "$@"
S
chmod +x "$SHIM/sed"
grep -q "DialogThemeData" flutter/lib/common.dart || PATH="$SHIM:$PATH" bash .github/patches/apply_flutter_3.44_source_patches.sh
FL="$(dirname "$(which flutter)")/../packages/flutter/lib/src/scheduler/binding.dart"
/usr/bin/sed -i '' 's#^\( *\)_setFramesEnabledState(false);#\1//_setFramesEnabledState(false);#' "$FL"

# 3. Брендинг Мирум
( set -a; source "${MIRUM_ENV:-$HOME/Ключи/mirum-udalennyj-dostup.env}"; set +a; bash "$HERE/patch.sh" "$SRC" )

# 4. Минимальная macOS 12.3 (как в их CI для arm64); Xcode 27 не принимает 10.14 у плагинов
/usr/bin/sed -i '' -E "s/MACOSX_DEPLOYMENT_TARGET=[0-9]+\.[0-9]+/MACOSX_DEPLOYMENT_TARGET=$MIN_MACOS/" build.py
/usr/bin/sed -i '' -E "s/platform :osx, '[^']*'/platform :osx, '$MIN_MACOS'/" flutter/macos/Podfile
/usr/bin/sed -i '' -E "s/osx_minimum_system_version = \"[0-9]+\.[0-9]+\"/osx_minimum_system_version = \"$MIN_MACOS\"/" Cargo.toml
/usr/bin/sed -i '' -E "s/MACOSX_DEPLOYMENT_TARGET = [0-9]+\.[0-9]+;/MACOSX_DEPLOYMENT_TARGET = $MIN_MACOS;/" flutter/macos/Runner.xcodeproj/project.pbxproj
grep -q 'config.build_settings\["MACOSX_DEPLOYMENT_TARGET"\]' flutter/macos/Podfile || /usr/bin/sed -i '' "s/^    flutter_additional_macos_build_settings(target)\$/    flutter_additional_macos_build_settings(target)\\
    target.build_configurations.each do |config|\\
      config.build_settings[\"MACOSX_DEPLOYMENT_TARGET\"] = \"$MIN_MACOS\"\\
    end/" flutter/macos/Podfile

# 5. Библиотеки видео и звука
vcpkg install --triplet arm64-osx --x-install-root="$VCPKG_ROOT/installed"

# 6. Мост Rust <-> Flutter
( cd flutter && flutter pub get )
RUSTUP_TOOLCHAIN=1.75 flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs \
  --dart-output ./flutter/lib/generated_bridge.dart --c-output ./flutter/macos/Runner/bridge_generated.h \
  --llvm-path "$LIBCLANG_PATH/libclang.dylib"
cp ./flutter/macos/Runner/bridge_generated.h ./flutter/ios/Runner/bridge_generated.h

# 7. Сборка. build.py в конце копирует service в RustDesk.app — у нас Mirum.app, делаем это сами.
rm -rf ./flutter/build/macos/Build/Products/Release/Mirum.app   # старое приложение не должно попасть в пакет, если сборка упадёт
python3 build.py --flutter --hwcodec --unix-file-copy-paste --screencapturekit || true
APP="$SRC/flutter/build/macos/Build/Products/Release/Mirum.app"
[ -d "$APP" ] || { echo "Mirum.app не собрался, смотри вывод выше"; exit 1; }
cp -f target/release/service "$APP/Contents/MacOS/"

# 8. Видимое название «Мирум доступ» (имя файла Mirum.app не меняем: от него зависят пути службы)
PL="$APP/Contents/Info.plist"
plutil -replace CFBundleName -string "Мирум доступ" "$PL"
plutil -replace CFBundleDisplayName -string "Мирум доступ" "$PL"
plutil -replace LSHasLocalizedDisplayName -bool true "$PL"
for l in ru en Base; do
  mkdir -p "$APP/Contents/Resources/$l.lproj"
  printf '"CFBundleName" = "Мирум доступ";\n"CFBundleDisplayName" = "Мирум доступ";\n' > "$APP/Contents/Resources/$l.lproj/InfoPlist.strings"
done

# 9. Подпись. Если в связке ключей есть Developer ID — подписываем им (с hardened runtime) и потом
#    отправляем в Apple на нотаризацию. Если нет — ad-hoc подпись, macOS будет предупреждать при открытии.
APP_ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
PKG_ID="$(security find-identity -v | sed -n 's/.*"\(Developer ID Installer: [^"]*\)".*/\1/p' | head -1)"
NOTARY_PROFILE="${MIRUM_NOTARY_PROFILE:-mirum-notary}"   # пароль хранится только в связке ключей (notarytool store-credentials)
if [ -n "$APP_ID" ]; then
  bash .github/scripts/sign-macos-app.sh "$APP" "$APP_ID" ./flutter/macos/Runner/Release.entitlements
  codesign --verify --deep --strict "$APP"
else
  echo "Developer ID не найден: ad-hoc подпись"
  codesign --force --deep -s - "$APP"
fi
"$APP/Contents/MacOS/Mirum" --version

# 10. Mirum.pkg: наш фон, кнопка «Установить», ставит в «Программы», после установки удаляет себя
PKGD="$HERE/pkg"
VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$PL")"
OUT="$B/pkg"; rm -rf "$OUT"; mkdir -p "$OUT/root" "$OUT/res"
cp -R "$APP" "$OUT/root/"
pkgbuild --analyze --root "$OUT/root" "$OUT/component.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool false "$OUT/component.plist"
pkgbuild --root "$OUT/root" --component-plist "$OUT/component.plist" --install-location /Applications \
  --identifier tech.mirum.dostup --version "$VER" --scripts "$PKGD/scripts" "$OUT/mirum-app.pkg" >/dev/null
cp "$PKGD/resources/"* "$OUT/res/"
sed "s/VERSION/$VER/" "$PKGD/distribution.xml" > "$OUT/distribution.xml"
SIGN_PKG=(); [ -n "$PKG_ID" ] && SIGN_PKG=(--sign "$PKG_ID" --timestamp)
productbuild --distribution "$OUT/distribution.xml" --resources "$OUT/res" --package-path "$OUT" ${SIGN_PKG[@]+"${SIGN_PKG[@]}"} "$OUT/Mirum.pkg" >/dev/null

# 11. Нотаризация в Apple: без неё macOS пишет «не удалось проверить на вредоносное ПО»
if [ -n "$APP_ID" ] && [ -n "$PKG_ID" ]; then
  xcrun notarytool submit "$OUT/Mirum.pkg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$OUT/Mirum.pkg"
  spctl -a -vv -t install "$OUT/Mirum.pkg"
fi
shasum -a 256 "$OUT/Mirum.pkg"
echo "Готово: $OUT/Mirum.pkg"
