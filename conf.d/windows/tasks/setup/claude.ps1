#MISE description="Point Claude Code's statusLine at claude-statusbar and install user-scope plugins, skills and MCP servers"
$ErrorActionPreference = 'Stop'

$marketplaces = @(
  'agent-plugins-for-eggplants=eggplants/agent-plugins'
  'claude-community=anthropics/claude-plugins-community'
  'claude-plugins-official=anthropics/claude-plugins-official'
  'cursor-plugins=cursor/plugins'
  'googlechrome=GoogleChrome/modern-web-guidance'
  'humanize-writing-skill=eggplants/humanize-writing-skill'
  'natural-japanese=coji/natural-japanese'
  'yomiyasu=nanaism/yomiyasu'
)
$plugins = @(
  'claude-security@claude-plugins-official'
  'commit@agent-plugins-for-eggplants'
  'copilot-review@agent-plugins-for-eggplants'
  'eli5@claude-community'
  'humanize-writing@humanize-writing-skill'
  'modern-web-guidance@googlechrome'
  'natural-japanese@natural-japanese'
  'pstack@cursor-plugins'
  'yomiyasu@yomiyasu'
  'japanese-oss-handbook@agent-plugins-for-eggplants'
)
$mcpServers = @(
  'bitwarden=BW_CLI_PATH=~/.config/bw-mtls/bw.cjs mcp-server-bitwarden'
  'trivy=trivy mcp'
)
$ghSkills = @(
  'security-audit=cloudflare/security-audit-skill'
)

$failed = @()
function Invoke-Claude {
  & claude @args
  if ($LASTEXITCODE) {
    $script:failed += "claude $args"
    Write-Warning "setup:claude: claude $args failed"
  }
}

if (-not (Get-Command claude -ErrorAction SilentlyContinue)) {
  throw 'setup:claude: claude is not installed; run mise bootstrap packages apply (winget:Anthropic.ClaudeCode)'
}

if (Get-Command trivy -ErrorAction SilentlyContinue) {
  & trivy plugin info mcp *> $null
  if ($LASTEXITCODE) { & trivy plugin install mcp }
}

$settings = Join-Path $HOME '.claude\settings.json'
$cmd = if (Test-Path $settings) { [string](Get-Content -Raw $settings | ConvertFrom-Json).statusLine.command } else { '' }
$exe = if ($cmd -match '^\s*"([^"]+)"') { $Matches[1] } elseif ($cmd -match '^\s*(\S+)') { $Matches[1] } else { '' }
if ([IO.Path]::GetFileNameWithoutExtension($exe) -notin 'cs', 'claude-statusbar' -or
  -not (Get-Command $exe -ErrorAction SilentlyContinue)) {
  & claude-statusbar --setup
  if ($LASTEXITCODE) {
    $failed += 'claude-statusbar --setup'
    Write-Warning 'setup:claude: claude-statusbar --setup failed'
  }
}

foreach ($s in $ghSkills) {
  $name, $repo = $s -split '=', 2
  if (Test-Path (Join-Path $HOME ".claude\skills\$name")) { continue }
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Warning "setup:claude: skipping skill ${name}: gh is not installed"
    continue
  }
  & gh auth status *> $null
  if ($LASTEXITCODE) {
    Write-Warning "setup:claude: skipping skill ${name}: run gh auth login first"
    continue
  }
  & gh skill install $repo $name --agent claude-code --scope user
}

$have = (claude plugin marketplace list --json | ConvertFrom-Json).name
$missing = @()
foreach ($m in $marketplaces) {
  $name, $source = $m -split '=', 2
  if ($have -notcontains $name) {
    Invoke-Claude plugin marketplace add --scope user $source
    if ($LASTEXITCODE) { $missing += $name }
  }
}
$have = (claude plugin list --json | ConvertFrom-Json | Where-Object scope -EQ 'user').id
foreach ($p in $plugins) {
  if ($have -notcontains $p -and $missing -notcontains ($p -split '@', 2)[1]) {
    Invoke-Claude plugin install --scope user $p
  }
}
foreach ($s in $mcpServers) {
  $name, $command = $s -split '=', 2
  $cmd = @(-split $command)
  $add = @('mcp', 'add', '--scope', 'user', $name)
  while ($cmd[0] -match '^[A-Za-z_]\w*=') {
    $add += '--env=' + $cmd[0].Replace('=~/', "=$HOME/")
    $cmd = @($cmd | Select-Object -Skip 1)
  }
  $exe = Get-Command $cmd[0] -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $exe) { continue }
  if ($exe.Extension -in '.cmd', '.bat') { $cmd = @('cmd', '/c') + $cmd }
  & claude mcp get $name *> $null
  if ($LASTEXITCODE) { Invoke-Claude @add -- @cmd }
}
if ($failed) { throw "setup:claude: failed: $($failed -join '; ')" }
