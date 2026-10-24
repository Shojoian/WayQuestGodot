# Rebuilds the WayFinder Sensors Android plugin (addons/wayfinder_sensors/bin/wayfinder_sensors.aar).
#
# No Gradle, no Android Studio: the plugin is one Java file compiled against
# android.jar and Godot's own Android library, then zipped into an .aar. That is
# all a Godot 4.2+ "v2" plugin needs: classes.jar + AndroidManifest.xml with the
# org.godotengine.plugin.v2.WayFinderSensors meta-data.
#
# Usage (from the project root):
#   powershell -ExecutionPolicy Bypass -File android\build_plugin.ps1
#
# Needs: a JDK 17+ on PATH (javac), and the Android SDK platforms dir. The Godot
# Android library (~100 MB) is downloaded once into build/android-plugin/.

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$work = Join-Path $root "build\android-plugin"
$addon_bin = Join-Path $root "addons\wayfinder_sensors\bin"
$manifest = Join-Path $root "android\plugin\src\main\AndroidManifest.xml"
$source = Join-Path $root "android\plugin\src\main\java\org\wayfinder\sensors\WayFinderSensors.java"
$godot_version = "4.7.2.stable"

$android_jar = Join-Path $env:LOCALAPPDATA "Android\Sdk\platforms\android-36\android.jar"
if (-not (Test-Path $android_jar)) {
    $sdk = $env:ANDROID_HOME
    if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA "Android\Sdk" }
    $candidate = Get-ChildItem (Join-Path $sdk "platforms") -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($candidate) { $android_jar = Join-Path $candidate.FullName "android.jar" }
}
if (-not (Test-Path $android_jar)) { throw "android.jar not found - install an Android SDK platform" }

New-Item -ItemType Directory -Force -Path $work, $addon_bin | Out-Null

# 1. Godot's Android library, for the GodotPlugin base class.
$aar = Join-Path $work "godot-lib.aar"
if (-not (Test-Path $aar)) {
    $url = "https://repo1.maven.org/maven2/org/godotengine/godot/$godot_version/godot-lib-$godot_version.aar"
    $url = "https://repo1.maven.org/maven2/org/godotengine/godot/$godot_version/godot-$godot_version.aar"
    Write-Host "downloading $url"
    Invoke-WebRequest -Uri $url -OutFile $aar -UseBasicParsing -TimeoutSec 600
}
$lib = Join-Path $work "godot-lib"
if (-not (Test-Path (Join-Path $lib "classes.jar"))) {
    if (Test-Path $lib) { Remove-Item $lib -Recurse -Force }
    [System.IO.Compression.ZipFile]::ExtractToDirectory($aar, $lib)
}

# 2. Compile, targeting Java 17 bytecode as Android expects.
$classes = Join-Path $work "classes"
if (Test-Path $classes) { Remove-Item $classes -Recurse -Force }
New-Item -ItemType Directory -Force -Path $classes | Out-Null
& javac --release 17 -Xlint:-options -d $classes -classpath "$android_jar;$(Join-Path $lib 'classes.jar')" $source
if ($LASTEXITCODE -ne 0) { throw "javac failed" }

# 3. classes.jar
$classes_jar = Join-Path $work "classes.jar"
if (Test-Path $classes_jar) { Remove-Item $classes_jar -Force }
$zip = [System.IO.Compression.ZipFile]::Open($classes_jar, [System.IO.Compression.ZipArchiveMode]::Create)
Get-ChildItem -Recurse -File $classes -Filter *.class | ForEach-Object {
    $rel = $_.FullName.Substring($classes.Length + 1).Replace("\", "/")
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $rel) | Out-Null
}
$zip.Dispose()

# 4. the .aar
$out = Join-Path $addon_bin "wayfinder_sensors.aar"
if (Test-Path $out) { Remove-Item $out -Force }
$zip = [System.IO.Compression.ZipFile]::Open($out, [System.IO.Compression.ZipArchiveMode]::Create)
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $manifest, "AndroidManifest.xml") | Out-Null
[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $classes_jar, "classes.jar") | Out-Null
$zip.Dispose()

Write-Host ("built " + $out + " (" + (Get-Item $out).Length + " bytes)")
