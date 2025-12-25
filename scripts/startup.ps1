# Starts Mosquitto service, Docker Desktop, waits for Docker engine, then starts containers or compose.
param(
    [string]$ComposePath = "$PSScriptRoot",
    [string[]]$Containers = @(), # e.g. "my-api","my-worker"
    [string]$DockerDesktopPath = "" # optional explicit path to Docker Desktop.exe
)

$ErrorActionPreference = "Stop"

# Ensure Mosquitto CLI tools are on PATH for this session if installed in the default location.
$mosquittoBin = "C:\\Program Files\\mosquitto"
if (Test-Path $mosquittoBin) {
    $env:Path = "$mosquittoBin;$env:Path"
}

function Start-Mosquitto {
    $svc = Get-Service -Name mosquitto -ErrorAction SilentlyContinue
    if ($null -eq $svc) { Write-Warning "Mosquitto service not found."; return }
    if ($svc.StartType -ne 'Automatic') { Set-Service -Name mosquitto -StartupType Automatic }
    if ($svc.Status -ne 'Running') { Start-Service mosquitto }
}

function Start-DockerDesktop {
    $proc = Get-Process -Name "Docker Desktop" -ErrorAction SilentlyContinue
    if ($null -ne $proc) { return $true }

    $candidates = @()
    if ($DockerDesktopPath) { $candidates += $DockerDesktopPath }
    $candidates += @(
        (Join-Path $Env:ProgramFiles "Docker\\Docker\\Docker Desktop.exe"),
        (Join-Path ${Env:ProgramFiles(x86)} "Docker\\Docker\\Docker Desktop.exe"),
        (Join-Path $Env:LOCALAPPDATA "Docker\\Docker\\Docker Desktop.exe")
    )

    foreach ($path in $candidates | Where-Object { $_ -and (Test-Path $_) }) {
        Start-Process $path | Out-Null
        return $true
    }

    Write-Warning "Docker Desktop not found; skipping Docker startup. Set -DockerDesktopPath to the executable if installed elsewhere."
    return $false
}

function Wait-DockerReady {
    for ($i=1; $i -le 30; $i++) {
        try { docker info | Out-Null; return }
        catch { Start-Sleep -Seconds 2 }
    }
    throw "Docker engine did not become ready in time"
}

function Start-Containers {
    $composeFile = Join-Path $ComposePath "docker-compose.yml"
    if (Test-Path $composeFile) {
        Push-Location $ComposePath
        try { docker compose up -d }
        finally { Pop-Location }
        return
    }
    if ($Containers.Count -gt 0) {
        docker start $Containers
    }
}

Start-Mosquitto
$dockerStarted = Start-DockerDesktop
if ($dockerStarted) {
    Wait-DockerReady
    Start-Containers
} else {
    Write-Warning "Docker steps skipped. Start Docker manually, then run: docker compose up -d  (or docker start <containers>)"
}

Write-Host "Startup complete."