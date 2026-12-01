
// Мирум: после успешной установки удаляем скачанный Mirum-Setup.exe.
// Путь передаёт упаковщик в MIRUM_SETUP_PATH. Удаляем только файл с именем Mirum-Setup*.exe.
// Упаковщик может ещё держать файл, поэтому скрытый cmd пробует удалить его до 5 минут.
fn mirum_delete_setup() {
    use std::os::windows::process::CommandExt;
    let Ok(p) = std::env::var("MIRUM_SETUP_PATH") else { return };
    let path = std::path::Path::new(&p);
    let name = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("")
        .to_lowercase();
    if !name.starts_with("mirum-setup") || !name.ends_with(".exe") || !path.is_file() || p.contains('"') {
        return;
    }
    // Путь идёт через переменную окружения, а не в строке команды: так спецсимволы в имени папки не мешают.
    let _ = std::process::Command::new("cmd")
        .raw_arg("/d /c \"for /l %i in (1,1,60) do @if exist \"%MIRUM_DEL%\" (del /f /q \"%MIRUM_DEL%\" >nul 2>&1 & ping -n 6 127.0.0.1 >nul)\"")
        .env("MIRUM_DEL", &p)
        .creation_flags(0x08000000 | 0x00000008) // CREATE_NO_WINDOW | DETACHED_PROCESS
        .spawn();
}
