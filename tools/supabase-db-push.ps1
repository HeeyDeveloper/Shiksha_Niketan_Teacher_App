param(
    [switch]$DryRun,
    [switch]$IncludeAll,
    [switch]$CliDebug,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
)

$projectRoot = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $projectRoot '.env'

if (-not (Test-Path $envFile)) {
    throw "Missing .env file at $envFile"
}

Get-Content $envFile | ForEach-Object {
    $line = $_.Trim()
    if (-not $line -or $line.StartsWith('#')) {
        return
    }

    $parts = $line -split '=', 2
    if ($parts.Count -ne 2) {
        return
    }

    $name = $parts[0].Trim()
    $value = $parts[1].Trim()

    if ($value.Length -ge 2 -and $value.StartsWith('"') -and $value.EndsWith('"')) {
        $value = $value.Substring(1, $value.Length - 2)
    }

    [Environment]::SetEnvironmentVariable($name, $value, 'Process')
}

$password = $env:SUPABASE_DB_PASSWORD
if ([string]::IsNullOrWhiteSpace($password)) {
    throw 'SUPABASE_DB_PASSWORD is missing in .env'
}

$args = @('db', 'push', '--linked', '-p', $password)

if ($DryRun) {
    $args += '--dry-run'
}

if ($IncludeAll) {
    $args += '--include-all'
}

if ($CliDebug) {
    $args = @('--debug') + $args
}

if ($ExtraArgs) {
    $args += $ExtraArgs
}

$displayArgs = @()
for ($i = 0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '-p' -and $i + 1 -lt $args.Count) {
        $displayArgs += '-p'
        $displayArgs += '********'
        $i++
        continue
    }

    $displayArgs += $args[$i]
}

Write-Host "Running: supabase $($displayArgs -join ' ')" -ForegroundColor Cyan
& supabase @args
$exitCode = $LASTEXITCODE

if ($exitCode -ne 0) {
    exit $exitCode
}
