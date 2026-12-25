param(
  [string]$BlenderPath = "",
  [string]$Only = ""
)

$ErrorActionPreference = "Stop"

$PipelineDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Resolve-Path (Join-Path $PipelineDir "..\..")
$CatalogPath = Join-Path $RepoRoot "assets\data\iraqi_cars.json"
$RawDir = Join-Path $RepoRoot "raw_models"
$IntermediateDir = Join-Path $PipelineDir "intermediate"
$OverridesPath = Join-Path $PipelineDir "car_overrides.json"
$FactoryScript = Join-Path $PipelineDir "blender_car_factory.py"
$CompressScript = Join-Path $PipelineDir "compress_cars.mjs"

function Resolve-BlenderExe {
  param([string]$Hint)
  if ($Hint -and (Test-Path $Hint)) { return (Resolve-Path $Hint).Path }

  $cmd = Get-Command blender -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }

  $searchRoots = @(
    "C:\Program Files\Blender Foundation",
    "C:\Program Files (x86)\Blender Foundation",
    "C:\Blender",
    "$env:LOCALAPPDATA\Programs\Blender Foundation",
    "D:\",
    "E:\",
    "F:\"
  )

  foreach ($root in $searchRoots) {
    if (-not (Test-Path $root)) { continue }
    if ($root -match "^[DEF]:\\$") {
      $dirs = Get-ChildItem -Path $root -Directory -Filter "*Blender*" -ErrorAction SilentlyContinue
      foreach ($d in $dirs) {
        $exe = Join-Path $d.FullName "blender.exe"
        if (Test-Path $exe) { return $exe }
        $sub = Get-ChildItem -Path $d.FullName -Directory -ErrorAction SilentlyContinue
        foreach ($s in $sub) {
          $exe2 = Join-Path $s.FullName "blender.exe"
          if (Test-Path $exe2) { return $exe2 }
        }
      }
    } else {
      $matches = Get-ChildItem -Path $root -Recurse -Depth 2 -Filter "blender.exe" -ErrorAction SilentlyContinue
      if ($matches) { return ($matches | Sort-Object FullName -Descending | Select-Object -First 1).FullName }
    }
  }
  return $null
}

$BlenderExe = Resolve-BlenderExe -Hint $BlenderPath
if (-not $BlenderExe) {
  Write-Host ""
  Write-Host "[ERROR] blender.exe was not found on PATH, C:\Program Files\Blender Foundation\, or D:\ / E:\." -ForegroundColor Red
  Write-Host "Drop Blender Portable into e.g. D:\Blender\ (so D:\Blender\blender.exe exists) OR pass:" -ForegroundColor Yellow
  Write-Host "  .\tools\car_3d_pipeline\build_all_cars.ps1 -BlenderPath 'E:\Blender\blender.exe'" -ForegroundColor Cyan
  exit 1
}

Write-Host "[1/2] Running Blender CLI Car Factory via: $BlenderExe" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $IntermediateDir | Out-Null

$blenderArgs = @(
  "--background",
  "--python-exit-code", "1",
  "--python", $FactoryScript,
  "--",
  "--catalog", $CatalogPath,
  "--raw-dir", $RawDir,
  "--out-dir", $IntermediateDir,
  "--overrides", $OverridesPath
)
if ($Only) {
  $blenderArgs += @("--only", $Only)
}

& $BlenderExe @blenderArgs
if ($LASTEXITCODE -ne 0) {
  Write-Host "[ERROR] Blender CLI factory failed with exit code $LASTEXITCODE." -ForegroundColor Red
  exit $LASTEXITCODE
}

Write-Host "[2/2] Running gltf-transform Draco + WebP Compression..." -ForegroundColor Cyan
node $CompressScript
if ($LASTEXITCODE -ne 0) {
  Write-Host "[ERROR] Draco compression failed with exit code $LASTEXITCODE." -ForegroundColor Red
  exit $LASTEXITCODE
}

Write-Host "[DONE] All 17 Iraqi 3D cars built and compressed into assets\models\cars\!" -ForegroundColor Green
