param([Parameter(Mandatory = $true)][string]$LockFile)

$lock = Get-Content -LiteralPath $LockFile -Raw
$hosts = @([regex]::Matches($lock, '(?m)^      url: "(https://(?:pub\.dev|pub\.flutter-io\.cn))"\s*$') |
    ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
if ($hosts.Count -ne 1) {
    throw "Expected one Pub registry in $LockFile."
}
$hosts[0]
