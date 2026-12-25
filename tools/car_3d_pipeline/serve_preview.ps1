param([int]$Port = 8089)
$RepoRoot = Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "..\..")
Write-Host "Starting local 3D Garage Preview server at:" -ForegroundColor Cyan
Write-Host "  http://127.0.0.1:$Port/tools/car_3d_pipeline/preview_3d_garage.html" -ForegroundColor Green
Set-Location $RepoRoot
python -m http.server $Port --bind 127.0.0.1
