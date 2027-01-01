$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    foreach ($tool in @('python','cargo','ffmpeg','ffprobe')) {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Install $tool and add it to PATH first." }
    }
    if (-not (Test-Path -LiteralPath '.venv\Scripts\python.exe')) {
        python -m venv .venv
        if ($LASTEXITCODE) { throw 'Python environment setup failed.' }
    }
    & '.venv\Scripts\python.exe' -m pip install --only-binary :all: -r Desktop\requirements.txt
    if ($LASTEXITCODE) { throw 'Could not install companion dependencies.' }
    cargo build --release --locked --offline
    if ($LASTEXITCODE) { throw 'Could not build the Rust media core.' }
    & '.venv\Scripts\python.exe' Desktop\studio.py
    if ($LASTEXITCODE) { throw 'The companion exited with an error.' }
} finally {
    Pop-Location
}
