#MISE description="Fetch the API key of gam's llama-server over ssh into ~/.config/opencode/gam-api-key, which opencode.json reads"
$ErrorActionPreference = 'Stop'

$dst = Join-Path $HOME '.config\opencode\gam-api-key'
$key = ''
if (Get-Command ssh -ErrorAction SilentlyContinue) {
  $out = & ssh -o BatchMode=yes -o ConnectTimeout=10 eggplants@gam.home.arpa 'grep -m1 -v ^# /etc/llama-server/api-keys' 2>$null
  if (-not $LASTEXITCODE) { $key = "$($out | Select-Object -First 1)".Trim() }
}
if (-not $key) {
  if ((Test-Path $dst) -and (Get-Item $dst).Length) {
    Write-Warning "setup:opencode: could not read the API key from gam over ssh; keeping $dst"
  } else {
    Write-Warning "setup:opencode: could not read the API key from gam over ssh; opencode cannot use gam until $dst holds it"
  }
  return
}

$have = if (Test-Path $dst) { "$(Get-Content -Raw $dst)".Trim() } else { '' }
if ($have -cne $key) {
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
  Set-Content -Path $dst -Value $key -Encoding ascii
}
