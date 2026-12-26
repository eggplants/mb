#MISE description="Import the GPG secret key from ~/.sec.key into Git for Windows' gpg"
$ErrorActionPreference = 'Stop'

$gpg = Join-Path (Split-Path (Split-Path (Get-Command git).Source)) 'usr\bin\gpg.exe'
if (-not (Test-Path $gpg)) { throw "setup:gpg: $gpg not found; is Git for Windows installed?" }

if ((& $gpg --list-secret-keys 2>$null) -match '^ *EE3A') {
  exit 0
}
$key = Join-Path $HOME '.sec.key'
if (-not (Test-Path $key)) {
  Write-Warning 'setup:gpg: skipped (place your GPG secret key at ~/.sec.key and re-run)'
  exit 0
}

& $gpg --import $key
if ($LASTEXITCODE) { throw 'setup:gpg: gpg --import failed' }
$fpr = ((& $gpg --with-colons --list-secret-keys) | Select-String '^fpr:' | Select-Object -First 1).Line.Split(':')[9]
"${fpr}:6:" | & $gpg --import-ownertrust
Remove-Item $key
