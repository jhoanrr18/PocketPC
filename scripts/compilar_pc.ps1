$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$agentDir = Join-Path $root 'pc_agent'
$desktopDir = Join-Path $root 'desktop_app'
$releaseDir = Join-Path $root 'release'
$agentOut = Join-Path $agentDir 'dist\verified'
$installerPath = Join-Path $releaseDir 'PocketPC-Setup.exe'

Write-Host '============================================' -ForegroundColor Cyan
Write-Host '  Compilando Pocket PC para Windows (x64)   ' -ForegroundColor Cyan
Write-Host '============================================' -ForegroundColor Cyan

# 1) Compilar el agente (PyInstaller + ícono oficial)
Write-Host "`n[1/3] Compilando agente (pc_agent)..." -ForegroundColor Yellow
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $agentDir 'build.ps1') -OutputDirectory '.\dist\verified'
if ($LASTEXITCODE -ne 0) {
    throw "Error al compilar pc_agent (código $LASTEXITCODE)."
}

$agentExe = Join-Path $agentOut 'PocketPCAgent.exe'
if (-not (Test-Path $agentExe)) {
    throw "No se generó $agentExe."
}

# 2) Compilar interfaz + instalador NSIS con Electron Builder
Write-Host "`n[2/3] Compilando aplicación de escritorio e instalador NSIS..." -ForegroundColor Yellow
Push-Location $desktopDir
try {
    if (-not (Test-Path (Join-Path $desktopDir 'node_modules'))) {
        Write-Host 'Instalando dependencias de desktop_app (npm ci)...' -ForegroundColor DarkGray
        & npm.cmd ci
        if ($LASTEXITCODE -ne 0) {
            throw "Error en npm ci (código $LASTEXITCODE)."
        }
    }

    & npm.cmd run build
    if ($LASTEXITCODE -ne 0) {
        throw "Error en npm run build (código $LASTEXITCODE)."
    }

    & npx.cmd electron-builder --win nsis --x64 --publish never
    if ($LASTEXITCODE -ne 0) {
        throw "Error en electron-builder (código $LASTEXITCODE)."
    }
}
finally {
    Pop-Location
}

# 3) Verificar / copiar instalador final a release\PocketPC-Setup.exe
Write-Host "`n[3/3] Preparando release\PocketPC-Setup.exe..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force $releaseDir | Out-Null

$fallbackInstaller = Join-Path $desktopDir 'release\installer\PocketPC-Setup.exe'
if (-not (Test-Path $installerPath) -and (Test-Path $fallbackInstaller)) {
    Copy-Item -Force $fallbackInstaller $installerPath
}

if (-not (Test-Path $installerPath)) {
    throw "No se encontró el instalador final en $installerPath."
}

$sizeMB = [math]::Round((Get-Item $installerPath).Length / 1MB, 2)
Write-Host "`nListo! Instalador generado:" -ForegroundColor Green
Write-Host "  $installerPath ($sizeMB MB)" -ForegroundColor White

Start-Process explorer.exe -ArgumentList "/select,`"$installerPath`""
