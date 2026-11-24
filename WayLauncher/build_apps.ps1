# Packs WayFinder and WayQuest into WayLauncher/apps/ so the launcher APK carries both.
# Run after changing either app, then export WayLauncher (Project > Export > Android).
# Usage: .\build_apps.ps1 [-Godot path\to\Godot_v4.7.2-stable_win64_console.exe]
param([string]$Godot = "$env:USERPROFILE\Downloads\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe")
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
$apps = Join-Path $PSScriptRoot "apps"
New-Item -ItemType Directory -Force $apps | Out-Null
foreach ($app in "WayFinder", "WayQuest") {
    Write-Host "Packing $app..."
    & $Godot --headless --path (Join-Path $root $app) --export-pack "Android" (Join-Path $apps "$app.pck")
    if ($LASTEXITCODE -ne 0) { throw "$app export failed" }
    # The launcher re-applies these settings (autoloads, input, orientation...) at runtime.
    Copy-Item (Join-Path $root "$app\project.godot") (Join-Path $apps "$app.cfg") -Force
}
# The phone reads the packs at random places; a compressed one would be unpacked from its start every time.
$gradle = Join-Path $PSScriptRoot "android/build/build.gradle"
if ((Test-Path $gradle) -and -not (Select-String $gradle -Pattern "noCompress" -Quiet)) {
    $text = [IO.File]::ReadAllText($gradle).Replace("aaptOptions {", "aaptOptions {`n            noCompress `"pck`"")
    [IO.File]::WriteAllText($gradle, $text)
}
Write-Host "Done. Now export WayLauncher."
