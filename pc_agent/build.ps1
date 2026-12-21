$ErrorActionPreference = 'Stop'
$agentDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $agentDirectory

try {
    $buildPython = Join-Path $agentDirectory '.venv\Scripts\python.exe'
    if (-not (Test-Path $buildPython)) {
        python -m venv .\.venv
        if ($LASTEXITCODE -ne 0) {
            throw "No se pudo crear el entorno virtual de compilación."
        }
    }

    & $buildPython -m pip install -r .\requirements-dev.txt
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudieron instalar las dependencias de compilación."
    }

    New-Item -ItemType Directory -Force .\build\spec | Out-Null
    & $buildPython -m PyInstaller `
        --noconfirm `
        --clean `
        --onefile `
        --console `
        --name PocketPCAgent `
        --distpath .\dist `
        --workpath .\build\work `
        --specpath .\build\spec `
        .\main.py
    if ($LASTEXITCODE -ne 0) {
        throw "PyInstaller terminó con código $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}
