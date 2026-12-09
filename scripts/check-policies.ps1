# Compares the gateway's live policies with tests/expected-policies.json and checks that every alias has a cost limit.
$api = "api-version=2026-11-01"
$ws = "https://management.azure.com$($env:GATEWAY_ID)/workspaces/default"
$expected = Get-Content "$PSScriptRoot/../tests/expected-policies.json" | ConvertFrom-Json

$live = @{ '(gateway)' = (az rest --url "$ws`?$api" | ConvertFrom-Json).properties.policies }
foreach ($a in (az rest --url "$ws/aliases?$api" | ConvertFrom-Json).value) { $live[$a.properties.aliasName] = $a.properties.policies }

$want = @{ '(gateway)' = $expected.gateway }
foreach ($p in $expected.aliases.PSObject.Properties) { $want[$p.Name] = $p.Value }

function Normalize($policies) {
    @($policies | ForEach-Object {
        $p = $_; $sorted = [ordered]@{}
        foreach ($k in ($p.PSObject.Properties.Name | Sort-Object)) { $sorted[$k] = $p.$k }
        $sorted | ConvertTo-Json -Depth 5 -Compress
    } | Sort-Object) -join "`n"
}

$problems = @()
foreach ($name in ($want.Keys + $live.Keys | Sort-Object -Unique)) {
    if (-not $live.ContainsKey($name)) { $problems += "$name is in expected-policies.json but not on the gateway"; continue }
    if (-not $want.ContainsKey($name)) { $problems += "$name exists on the gateway but is not in expected-policies.json"; continue }
    if ((Normalize $live[$name]) -ne (Normalize $want[$name])) { $problems += "$name policies differ from expected-policies.json. Live: $((Normalize $live[$name]) -replace "`n", ' ')" }
    if ($name -ne '(gateway)' -and -not ($live[$name] | Where-Object type -eq 'costLimit')) { $problems += "$name has no cost limit" }
}

$summary = @("### Policy check", "")
if ($problems) { $summary += $problems | ForEach-Object { "- ❌ $_" } } else { $summary += "✅ All $($live.Count - 1) aliases and the gateway match expected-policies.json, and every alias has a cost limit." }
if ($env:GITHUB_STEP_SUMMARY) { $summary | Add-Content $env:GITHUB_STEP_SUMMARY }
$summary | Write-Host
if ($problems) { exit 1 }
