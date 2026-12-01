#!/usr/bin/env bash
# Мирум: превращает исходники RustDesk в приложение «Мирум».
#   MIRUM_HOST=... MIRUM_KEY=... client/build/patch.sh /путь/к/rustdesk
# Значения MIRUM_HOST и MIRUM_KEY берутся из ~/Ключи (на Mac) или из секретов GitHub.
# В репозиторий они не попадают, и скрипт их не печатает.
set -euo pipefail

SRC="${1:?Укажи папку с исходниками RustDesk}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"     # папка client/
BR="$HERE/branding"
: "${MIRUM_HOST:?Нет MIRUM_HOST}"
: "${MIRUM_KEY:?Нет MIRUM_KEY}"
export MIRUM_HOST MIRUM_KEY

RUSTDESK_VERSION="1.5.3"
grep -q "^version = \"$RUSTDESK_VERSION\"" "$SRC/Cargo.toml" || { echo "Ожидаю RustDesk $RUSTDESK_VERSION"; exit 1; }

CFG="$SRC/libs/hbb_common/src/config.rs"

# Видимое название приложения. Внутреннее имя остаётся Mirum: от него зависят папки и пути.
DISPLAY_NAME="Мирум доступ"

# Точечная замена текста: падает, если места для правки нет (значит, RustDesk поменялся)
rep() {
  # Переводы строк могут быть CRLF (git на Windows): ищем с \r?\n и сохраняем стиль файла
  OLD="$2" NEW="$3" perl -0pi -e 'BEGIN{$q=quotemeta($ENV{OLD});$q=~s/\\\n/\\r?\\n/g;$n=$ENV{NEW};$c=0} $nn=$n; $nn=~s/\n/\r\n/g if /\r\n/; $c+=s/$q/$nn/; END{exit($c?0:3)}' "$1" \
    || { echo "Не нашёл место для правки в $1"; exit 1; }
}

# 1. Наш сервер и ключ (ключ подставляется из переменной окружения, в логах его нет)
perl -0pi -e 's/pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[[^\]]*\];/pub const RENDEZVOUS_SERVERS: &[&str] = &["$ENV{MIRUM_HOST}"];/' "$CFG"
perl -pi -e 's/^pub const RS_PUB_KEY: &str = ".*";/pub const RS_PUB_KEY: &str = "$ENV{MIRUM_KEY}";/' "$CFG"

# 2. Название приложения (латиницей: оно же имя папок и ссылок mirum://)
perl -pi -e 's/RwLock::new\("RustDesk"\.to_owned\(\)\)/RwLock::new("Mirum".to_owned())/' "$CFG"

# 3. Фирменный цвет вместо синего
perl -pi -e 's/0xFF0071FF/0xFFC8373B/g; s/0x770071FF/0x77C8373B/g; s/0xAA0071FF/0xAAC8373B/g' "$SRC/flutter/lib/common.dart"

# 3b. Заголовки окон «Мирум доступ»
rep "$SRC/flutter/lib/common.dart" 'String getWindowName({WindowType? overrideType}) {
  final name = bind.mainGetAppNameSync();' "String getWindowName({WindowType? overrideType}) {
  final name = '${DISPLAY_NAME}';"
rep "$SRC/flutter/lib/main.dart" '              : bind.mainGetAppNameSync(),' "              : '${DISPLAY_NAME}',"
# Заголовок вкладок в Windows был вписан как "RustDesk"
rep "$SRC/flutter/lib/desktop/widgets/tabbar_widget.dart" '"RustDesk",
                              style: TextStyle(fontSize: 13),' "\"${DISPLAY_NAME}\",
                              style: TextStyle(fontSize: 13),"
# Тексты интерфейса: RustDesk сам заменяет слово «RustDesk» на имя приложения (Mirum), ставим видимое имя.
# Строка «Основано на RustDesk» (powered_by_me) остаётся как есть — это упоминание автора.
rep "$SRC/src/lang.rs" '                if !app_name.contains("RustDesk") {
                    s = s.replace("RustDesk", &app_name);' "                if !app_name.contains(\"RustDesk\") {
                    s = s.replace(\"RustDesk\", \"${DISPLAY_NAME}\");"
# Окно приложения: логотип МирУм, тёмная тема по умолчанию, кирпичный баннер «Разрешения»
cp "$BR/logo.png" "$SRC/flutter/assets/logo.png"
cp "$BR/logo_light.png" "$SRC/flutter/assets/logo_light.png"
rep "$SRC/flutter/lib/common.dart" '    return themeModeFromString(bind.mainGetLocalOption(key: kCommConfKeyTheme));' "    final v = bind.mainGetLocalOption(key: kCommConfKeyTheme);
    return themeModeFromString(v.isEmpty ? 'dark' : v);"
rep "$SRC/flutter/lib/desktop/pages/desktop_home_page.dart" '                  Color.fromARGB(255, 226, 66, 188),
                  Color.fromARGB(255, 244, 114, 124),' '                  Color.fromARGB(255, 200, 55, 59),
                  Color.fromARGB(255, 226, 71, 74),'
# Клиент всегда ходит на наш сервер (он вшит), поэтому подсказка «настройте собственный сервер» не нужна
rep "$SRC/src/common.rs" 'crate::get_custom_rendezvous_server(get_option("custom-rendezvous-server")).is_empty()' 'false // Мирум: свой сервер вшит в сборку'

# Главное окно по нашему дизайну: client/build/flutter/mirum_home.dart (part-файл главной страницы)
HOME="$SRC/flutter/lib/desktop/pages/desktop_home_page.dart"
cp "$HERE/build/flutter/mirum_home.dart" "$SRC/flutter/lib/desktop/pages/mirum_home.dart"
rep "$HOME" "import '../widgets/button.dart';" "import '../widgets/button.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';

part 'mirum_home.dart';"
rep "$HOME" '    return _buildBlock(
        child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildLeftPane(context),
        if (!isIncomingOnly) const VerticalDivider(width: 1),
        if (!isIncomingOnly) Expanded(child: buildRightPane(context)),
      ],
    ));' '    // Мирум: своё главное окно вместо двух панелей RustDesk
    return _buildBlock(child: buildMirumHome(context));'

# Меню Mac: «О программе», «Скрыть», «Завершить»
XIB="$SRC/flutter/macos/Runner/Base.lproj/MainMenu.xib"
rep "$XIB" 'title="About APP_NAME"' "title=\"О программе «${DISPLAY_NAME}»\""
rep "$XIB" 'title="Hide APP_NAME"' "title=\"Скрыть ${DISPLAY_NAME}\""
rep "$XIB" 'title="Quit APP_NAME"' "title=\"Завершить ${DISPLAY_NAME}\""
perl -pi -e "s/title=\"APP_NAME\"/title=\"${DISPLAY_NAME}\"/g" "$XIB"

# 4. Логотип внутри приложения и иконки
cp "$BR/icon.svg" "$SRC/flutter/assets/icon.svg"
cp "$BR/icons/icon-1024.png" "$SRC/res/icon.png"
cp "$BR/icons/icon-1024.png" "$SRC/res/mac-icon.png"
for f in 32x32.png 64x64.png 128x128.png 128x128@2x.png; do cp "$BR/icons/$f" "$SRC/res/$f"; done
cp "$BR/icons/icon.ico" "$SRC/res/icon.ico"

# 5. macOS
XC="$SRC/flutter/macos/Runner/Configs/AppInfo.xcconfig"
perl -pi -e 's/^PRODUCT_NAME = .*/PRODUCT_NAME = Mirum/; s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = tech.mirum.dostup/' "$XC"
cp "$BR/icons/AppIcon.icns" "$SRC/flutter/macos/Runner/AppIcon.icns"
# В проекте Xcode идентификатор прописан отдельно и перекрывает xcconfig
perl -pi -e 's/PRODUCT_BUNDLE_IDENTIFIER = com\.carriez\.rustdesk;/PRODUCT_BUNDLE_IDENTIFIER = tech.mirum.dostup;/' "$SRC/flutter/macos/Runner.xcodeproj/project.pbxproj"

# 6. Windows
RC="$SRC/flutter/windows/runner/Runner.rc"   # файл в UTF-8 (#pragma code_page(65001))
rep "$RC" '"RustDesk Remote Desktop"' "\"${DISPLAY_NAME}\""
rep "$RC" 'VALUE "ProductName", "RustDesk"' "VALUE \"ProductName\", \"${DISPLAY_NAME}\""
MAIN="$SRC/flutter/windows/runner/main.cpp"
perl -pi -e 's/std::wstring app_name = L"RustDesk";/std::wstring app_name = L"Mirum";/' "$MAIN"
# Заголовок окна до запуска Flutter (кириллица через \u, чтобы не зависеть от кодировки компилятора)
rep "$MAIN" '    window_title = app_name;' '    window_title = L"\u041C\u0438\u0440\u0443\u043C \u0434\u043E\u0441\u0442\u0443\u043F";'
cp "$BR/icons/icon.ico" "$SRC/flutter/windows/runner/resources/app_icon.ico"

# Установка в Windows: папка и ярлыки в меню «Пуск», на рабочем столе и в «Программах» называются «Мирум доступ».
# Скрипт установки уже переключён на UTF-8 (chcp 65001), так что кириллица в нём работает.
WIN="$SRC/src/platform/windows.rs"
rep "$WIN" '"%ProgramData%\\Microsoft\\Windows\\Start Menu\\Programs\\{}",
        crate::get_app_name()' "\"%ProgramData%\\\\Microsoft\\\\Windows\\\\Start Menu\\\\Programs\\\\${DISPLAY_NAME}\""
rep "$WIN" 'copy /Y \"{tmp_path}\\{app_name}.lnk\" \"{start_menu}\\\"' "copy /Y \\\"{tmp_path}\\\\{app_name}.lnk\\\" \\\"{start_menu}\\\\${DISPLAY_NAME}.lnk\\\""
rep "$WIN" '\"%PUBLIC%\\Desktop\\\"",' "\\\"%PUBLIC%\\\\Desktop\\\\${DISPLAY_NAME}.lnk\\\"\","
rep "$WIN" 'if exist \"%PUBLIC%\\Desktop\\{app_name}.lnk\" del /f /q \"%PUBLIC%\\Desktop\\{app_name}.lnk\"' "if exist \\\"%PUBLIC%\\\\Desktop\\\\${DISPLAY_NAME}.lnk\\\" del /f /q \\\"%PUBLIC%\\\\Desktop\\\\${DISPLAY_NAME}.lnk\\\""
rep "$WIN" 'reg add {subkey} /f /v DisplayName /t REG_SZ /d \"{app_name}\"' "reg add {subkey} /f /v DisplayName /t REG_SZ /d \\\"${DISPLAY_NAME}\\\""

# Свойства файлов .exe (видны в «Свойствах», UAC и SmartScreen). Копирайт RustDesk оставляем.
for T in "$SRC/Cargo.toml" "$SRC/libs/portable/Cargo.toml"; do
  rep "$T" 'ProductName = "RustDesk"' "ProductName = \"${DISPLAY_NAME}\""
  rep "$T" 'FileDescription = "RustDesk Remote Desktop"' "FileDescription = \"${DISPLAY_NAME}\""
done
rep "$SRC/libs/portable/Cargo.toml" 'OriginalFilename = "rustdesk.exe"' 'OriginalFilename = "Mirum-Setup.exe"'
rep "$SRC/Cargo.toml" 'OriginalFilename = "rustdesk.exe"' 'OriginalFilename = "Mirum.exe"'

# Установщик Mirum-Setup.exe удаляет себя после успешной установки.
# Упаковщик передаёт приложению путь к себе, приложение после установки запускает
# скрытый cmd, который несколько минут пытается удалить файл (пока упаковщик его держит).
rep "$SRC/libs/portable/src/main.rs" '    cmd.env(APPNAME_RUNTIME_ENV_KEY, exe_name);' '    cmd.env(APPNAME_RUNTIME_ENV_KEY, exe_name);
    cmd.env("MIRUM_SETUP_PATH", &exe);'
rep "$WIN" '    run_after_run_cmds(silent);
    Ok(())
}' '    run_after_run_cmds(silent);
    mirum_delete_setup();
    Ok(())
}'
cat "$HERE/build/windows-delete-setup.rs" >> "$WIN"

# 7. iPhone и iPad
cp "$BR/icons/ios/"*.png "$SRC/flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset/"

# Проверка, что всё подменилось (значения не печатаем)
fail=0
grep -q "RENDEZVOUS_SERVERS: &\[&str\] = &\[\"$MIRUM_HOST\"\]" "$CFG" || { echo "Не подменился сервер"; fail=1; }
grep -qF "RS_PUB_KEY: &str = \"$MIRUM_KEY\"" "$CFG" || { echo "Не подменился ключ"; fail=1; }
grep -q 'RwLock::new("Mirum"' "$CFG" || { echo "Не подменилось название"; fail=1; }
grep -q "0xFFC8373B" "$SRC/flutter/lib/common.dart" || { echo "Не подменился цвет"; fail=1; }
grep -q "PRODUCT_NAME = Mirum" "$XC" || { echo "Не подменилось имя macOS"; fail=1; }
grep -q 'L"Mirum"' "$SRC/flutter/windows/runner/main.cpp" || { echo "Не подменилось имя Windows"; fail=1; }
grep -q 'title="[A-Za-z ]*APP_NAME"' "$SRC/flutter/macos/Runner/Base.lproj/MainMenu.xib" && { echo "Не подменилось меню Mac"; fail=1; }
grep -q "fn mirum_delete_setup" "$SRC/src/platform/windows.rs" || { echo "Нет самоудаления установщика"; fail=1; }
[ "$fail" = 0 ] && echo "Мирум: исходники подготовлены (RustDesk $RUSTDESK_VERSION)" || exit 1
