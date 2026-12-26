$ErrorActionPreference = 'Stop'

$repo = 'https://github.com/eggplants/mb.git'
$configDir = Join-Path $HOME '.config\mise'
function Die([string]$msg) { throw "bootstrap.ps1: $msg" }
function Update-SessionPath {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

if ((Test-Path Env:MISE_ENV) -or (Test-Path Env:MISE_PROFILE) -or (Test-Path Env:MISE_ENVIRONMENT)) {
  Die 'unset MISE_ENV / MISE_PROFILE / MISE_ENVIRONMENT first'
}
if ($env:OS -ne 'Windows_NT') { Die 'this is the Windows bootstrap; elsewhere run bootstrap.sh' }
$envList = '["windows"]'

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
  Die 'winget not found; install App Installer from the Microsoft Store first'
}

foreach ($id in 'Git.Git', 'jdx.mise', 'Microsoft.PowerShell') {
  winget list --id $id --exact --accept-source-agreements | Out-Null
  if ($LASTEXITCODE) {
    winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE) { Die "winget install $id failed" }
  }
}
Update-SessionPath

if (-not (Test-Path $configDir)) {
  git clone $repo $configDir
  if ($LASTEXITCODE) { Die "git clone $repo failed" }
} elseif ((git -C $configDir config --get remote.origin.url) -notmatch 'eggplants/(mb|mise-bootstrap)(\.git)?/?$') {
  Die "$configDir exists and is not a checkout of $repo; move it away first"
}
$miserc = Join-Path $configDir 'miserc.local.toml'
if (-not (Test-Path $miserc)) { [IO.File]::WriteAllText($miserc, "env = $envList`n") }

$min = [version][regex]::Match((Get-Content (Join-Path $configDir 'config.toml') -Raw), '(?m)^min_version = "([0-9.]+)"').Groups[1].Value
function Get-MiseVersion {
  $v = [regex]::Match("$(mise --version)", '^[0-9]+\.[0-9]+\.[0-9]+').Value
  if ($v) { [version]$v } else { [version]'0.0.0' }
}
$have = Get-MiseVersion
if ($have -lt $min) {
  winget upgrade --id jdx.mise --exact --silent --accept-package-agreements --accept-source-agreements
  Update-SessionPath
  $have = Get-MiseVersion
  if ($have -lt $min) {
    Die "mise $have is older than min_version $min, and WinGet has nothing newer yet; install mise by hand (https://mise.jdx.dev/installing-mise.html#windows-manual) or wait, then run this again"
  }
}

Set-Location $HOME
mise bootstrap @args
if ($LASTEXITCODE) { throw "bootstrap.ps1: mise bootstrap failed (exit $LASTEXITCODE)" }
