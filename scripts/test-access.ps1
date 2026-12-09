# Calls each alias as the logged-in identity and checks the HTTP status against tests/access-scenarios.json.
param([Parameter(Mandatory)][string]$Identity)

$scenarios = Get-Content "$PSScriptRoot/../tests/access-scenarios.json" | ConvertFrom-Json | Where-Object identity -eq $Identity
$token = az account get-access-token --scope https://ai.gateway.azure.com/.default --query accessToken -o tsv
$failed = 0
$summary = @("### Access as $Identity", "", "| Alias | Expected | Got | Result | Why |", "|---|---|---|---|---|")

foreach ($s in $scenarios) {
    $body = @{ model = $s.alias; max_tokens = 1; messages = @(@{ role = 'user'; content = 'Hi' }) } | ConvertTo-Json -Depth 5
    $r = Invoke-WebRequest -Method Post -Uri $env:GATEWAY_URL -Body $body -ContentType 'application/json' -SkipHttpErrorCheck `
        -Headers @{ Authorization = "Bearer $token"; 'anthropic-version' = '2023-06-01' }
    $ok = $r.StatusCode -eq $s.expect
    if (-not $ok) { $failed++ }
    Write-Host ("{0} {1,-25} expected {2}, got {3}" -f ($(if ($ok) { 'PASS' } else { 'FAIL' })), $s.alias, $s.expect, $r.StatusCode)
    $summary += "| $($s.alias) | $($s.expect) | $($r.StatusCode) | $(if ($ok) { '✅' } else { '❌' }) | $($s.why) |"
}

if ($env:GITHUB_STEP_SUMMARY) { $summary | Add-Content $env:GITHUB_STEP_SUMMARY }
if ($failed) { Write-Error "$failed scenario(s) failed"; exit 1 }
