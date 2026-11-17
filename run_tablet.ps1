# Runs the app on a connected Android device, pointing it at this PC's current Wi-Fi IP.
# Usage: .\run_tablet.ps1   (extra args are passed to flutter run, e.g. -d <deviceId>)
$ip = (Get-NetIPAddress -InterfaceAlias 'Wi-Fi' -AddressFamily IPv4 -ErrorAction SilentlyContinue |
       Where-Object { $_.IPAddress -notlike '169.254.*' } | Select-Object -First 1).IPAddress
if (-not $ip) { Write-Error 'Could not find a Wi-Fi IPv4 address. Is the PC connected to Wi-Fi?'; exit 1 }
$url = "http://${ip}:5000/api"
Write-Host "Using backend: $url"
flutter run --dart-define=API_BASE_URL=$url @args
