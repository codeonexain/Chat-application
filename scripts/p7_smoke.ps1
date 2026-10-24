# P7 lite smoke: burst /v1/meta and report ws_connections.
param(
  [string]$Base = "http://localhost:8080",
  [int]$N = 40
)

Write-Host "P7 smoke against $Base ($N requests)"
$ok = 0
$fail = 0
for ($i = 0; $i -lt $N; $i++) {
  try {
    $r = Invoke-WebRequest -Uri "$Base/v1/meta" -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200) { $ok++ } else { $fail++ }
  } catch {
    $fail++
  }
}

try {
  $meta = Invoke-RestMethod -Uri "$Base/v1/meta"
  Write-Host "meta version=$($meta.version) ws_connections=$($meta.ws_connections)"
} catch {
  Write-Host "meta fetch failed: $_"
  exit 1
}

Write-Host "result ok=$ok fail=$fail"
if ($fail -gt 0) { exit 1 }
