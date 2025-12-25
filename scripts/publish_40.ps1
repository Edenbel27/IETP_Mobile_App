param(
  [string]$Broker = "192.168.229.200",
  [int]$Port = 1883,
  [string]$Topic = "devices/quake01/telemetry",
  [int]$Count = 40,
  [int]$IntervalMs = 500,
  [switch]$Tolerant
)

$ErrorActionPreference = "Stop"

# Resolve mosquitto_pub path: prefer default install, else rely on PATH
$pubPath = "C:\Program Files\mosquitto\mosquitto_pub.exe"
if (-not (Test-Path $pubPath)) { $pubPath = "mosquitto_pub" }

Write-Host "Publishing $Count messages to ${Broker}:${Port} on '$Topic'..."

for ($i = 1; $i -le $Count; $i++) {
  $ts  = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $mag = [Math]::Round((Get-Random -Minimum 0.02 -Maximum 4.5), 3)

  if ($Tolerant) {
    # Unquoted keys; build the payload first so variables are expanded
    $msg = "{ts:$ts,mag:$mag}"
    & $pubPath -h $Broker -p $Port -t $Topic -m $msg
  } else {
    # Strict JSON using format string to avoid escape noise
    $json = ('{"ts":{0},"mag":{1}}' -f $ts, $mag)
    & $pubPath -h $Broker -p $Port -t $Topic -m $json
  }

  Start-Sleep -Milliseconds $IntervalMs
}

Write-Host "Done."