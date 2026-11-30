[CmdletBinding()]
param(
    [ValidateSet("all", "backend", "frontend")]
    [string]$Service = "all",
    [ValidatePattern("^[A-Za-z0-9._-]{8,128}$")]
    [string]$CameraToken = "local-dev-camera-token"
)

$ErrorActionPreference = "Stop"
$repoRoot = $PSScriptRoot
$python = Join-Path $repoRoot ".venv\Scripts\python.exe"
$frontendRoot = Join-Path $repoRoot "alert-buddy-tech-main"
$npmModules = Join-Path $frontendRoot "node_modules"

if (-not (Test-Path $python)) {
    throw "Python virtualenv not found at $python. Create it and install requirements.txt first."
}
if (-not (Test-Path $npmModules)) {
    throw "Frontend dependencies not found. Run 'npm install' from alert-buddy-tech-main first."
}
$npmCommand = Get-Command npm.cmd -ErrorAction SilentlyContinue
if (-not $npmCommand) {
    throw "npm.cmd was not found on PATH. Install Node.js LTS and reopen PowerShell."
}

if ($Service -eq "all") {
    $shellPath = (Get-Process -Id $PID).Path
    $childProcesses = @()
    foreach ($childService in @("backend", "frontend")) {
        $arguments = @(
            "-NoExit",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            "`"$PSCommandPath`"",
            "-Service",
            $childService,
            "-CameraToken",
            $CameraToken
        )
        $childProcesses += Start-Process `
            -FilePath $shellPath `
            -ArgumentList $arguments `
            -PassThru
    }

    Write-Host "Painel local: http://localhost:5173/central"
    Write-Host "API local:    http://localhost:8001/docs"
    Write-Host "Token local:  $CameraToken"
    Write-Host "Janelas PowerShell (PID): $($childProcesses.Id -join ', ')"
    Write-Host "Use esse token e o IP local do computador na configuracao temporaria da ESP32."
    Write-Host "Este modo usa SQLite local e MODO_TESTE; nao envia notificacoes externas."
    return
}

if ($Service -eq "backend") {
    Set-Location $repoRoot
    $existingListener = Get-NetTCPConnection `
        -State Listen `
        -LocalPort 8001 `
        -ErrorAction SilentlyContinue
    if ($existingListener) {
        $existingHealth = $null
        try {
            $existingHealth = Invoke-RestMethod `
                -Uri "http://127.0.0.1:8001/api/health" `
                -TimeoutSec 3
        } catch {
            throw "Port 8001 is occupied by another service; stop it before starting the local API."
        }
        if ($existingHealth.mode -eq "local") {
            Write-Host "Local API already running on port 8001; reusing it."
            exit 0
        }
        throw "Port 8001 is occupied by a non-local SOS API; refusing to replace it."
    }

    $env:CAMERA_TOKEN = $CameraToken
    $env:SOS_LOCAL_DEV = "true"
    $env:SOS_LOCAL_DB_PATH = Join-Path $repoRoot "backend\local_alertas.sqlite3"
    $env:MODO_TESTE = "true"
    $env:ALLOWED_ORIGINS = "http://localhost:5173,http://127.0.0.1:5173"
    & $python -m uvicorn backend.app:app --host 0.0.0.0 --port 8001 --reload
    exit $LASTEXITCODE
}

Set-Location $frontendRoot
$env:VITE_API_URL = "http://localhost:8001"
$env:VITE_LOCAL_API_MODE = "true"
& $npmCommand.Source run dev -- --host 0.0.0.0 --port 5173
exit $LASTEXITCODE
