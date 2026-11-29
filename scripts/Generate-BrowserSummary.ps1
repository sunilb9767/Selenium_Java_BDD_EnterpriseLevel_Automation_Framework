# Generate a browser-wise HTML summary from an existing TestNG XML report.
# No Selenium, Cucumber, or TestNG test implementation changes are required.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$InputXml,
    [Parameter(Mandatory = $true)][string]$OutputHtml
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $InputXml -PathType Leaf)) {
    throw "TestNG XML report not found: $InputXml"
}

[xml]$document = Get-Content -LiteralPath $InputXml -Raw
$testGroups = @($document.SelectNodes('//suite/test'))
if ($testGroups.Count -eq 0) {
    throw 'No TestNG suite/test groups were found in the XML report.'
}

$results = @()
foreach ($testGroup in $testGroups) {
    $groupName = [string]$testGroup.GetAttribute('name')
    $browser = switch -Regex ($groupName) {
        '^Chrome([_-]|$)'  { 'Chrome';  break }
        '^Firefox([_-]|$)' { 'Firefox'; break }
        '^Edge([_-]|$)'    { 'Edge';    break }
        default             { $groupName }
    }

    # Count scenario execution methods, excluding TestNG configuration methods.
    $methods = @($testGroup.SelectNodes('.//test-method[@name="runScenario"]'))
    $passed  = @($methods | Where-Object { $_.GetAttribute('status') -eq 'PASS' }).Count
    $failed  = @($methods | Where-Object { $_.GetAttribute('status') -eq 'FAIL' }).Count
    $skipped = @($methods | Where-Object { $_.GetAttribute('status') -eq 'SKIP' }).Count

    $results += [pscustomobject]@{
        Browser = $browser
        Group   = $groupName
        Passed  = $passed
        Failed  = $failed
        Skipped = $skipped
        Total   = ($passed + $failed + $skipped)
    }
}

$ordered = @($results | Sort-Object Browser)
$passTotal = [int](($ordered | Measure-Object -Property Passed -Sum).Sum)
$failTotal = [int](($ordered | Measure-Object -Property Failed -Sum).Sum)
$skipTotal = [int](($ordered | Measure-Object -Property Skipped -Sum).Sum)
$allTotal = $passTotal + $failTotal + $skipTotal

$rows = foreach ($item in $ordered) {
    $browser = [System.Net.WebUtility]::HtmlEncode([string]$item.Browser)
    $group   = [System.Net.WebUtility]::HtmlEncode([string]$item.Group)
    $status  = if ($item.Failed -gt 0) { '<span class="status fail">Failures detected</span>' } elseif ($item.Total -eq 0) { '<span class="status neutral">No scenarios</span>' } else { '<span class="status pass">All passed</span>' }
    "<tr><td><strong>$browser</strong><span class='group'>$group</span></td><td>$($item.Total)</td><td class='passed'>$($item.Passed)</td><td class='failed'>$($item.Failed)</td><td>$($item.Skipped)</td><td>$status</td></tr>"
}
$rowsHtml = $rows -join "`n"
$timestamp = [System.Net.WebUtility]::HtmlEncode((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))

$html = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Cross-browser Test Execution Summary</title>
<link rel="stylesheet" href="style.css">
</head>
<body>
<main>
<h1>Cross-browser test execution</h1>
<p class="subtitle">TestNG scenario results | Generated: $timestamp</p>
<section class="metrics" aria-label="Overall summary">
  <div class="metric"><div class="number">$allTotal</div><div class="name">Total executions</div></div>
  <div class="metric"><div class="number">$passTotal</div><div class="name">Passed</div></div>
  <div class="metric"><div class="number">$failTotal</div><div class="name">Failed</div></div>
  <div class="metric"><div class="number">$skipTotal</div><div class="name">Skipped</div></div>
</section>
<section class="table-wrap"><table>
<thead><tr><th>Browser</th><th>Executed</th><th>Passed</th><th>Failed</th><th>Skipped</th><th>Result</th></tr></thead>
<tbody>
$rowsHtml
</tbody>
</table></section>
<p class="note">Counts are TestNG runScenario method entries grouped by browser test. For detailed assertions and failure screenshots, open the existing Extent Spark Report - Initial in Jenkins. This summary is informational and does not change the build result.</p>
</main>
</body>
</html>
"@

$parent = Split-Path -Path $OutputHtml -Parent
if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
}
[System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($OutputHtml), $html, [System.Text.UTF8Encoding]::new($false))

# Publish CSS as a separate file, avoiding inline-style restrictions in Jenkins HTML Publisher.
$cssPath = Join-Path -Path ([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($OutputHtml))) -ChildPath 'style.css'
$css = @'
  :root { color-scheme: light; }
  body { margin:0; background:#f5f7fb; color:#192338; font:15px/1.55 Arial,Helvetica,sans-serif; }
  main { max-width:960px; margin:42px auto; padding:0 22px; }
  h1 { font-size:28px; margin:0 0 4px; }
  .subtitle { color:#63718a; margin:0 0 24px; }
  .metrics { display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:12px; margin-bottom:24px; }
  .metric { background:white; padding:18px; border:1px solid #e3e8f1; border-radius:12px; }
  .metric .number { font-size:30px; line-height:1.1; font-weight:700; }
  .metric .name { color:#67758d; margin-top:6px; font-size:13px; }
  .table-wrap { background:white; border:1px solid #e3e8f1; border-radius:12px; overflow:auto; }
  table { border-collapse:collapse; width:100%; min-width:650px; }
  th { text-align:left; background:#f9fafc; color:#63718a; font-size:12px; text-transform:uppercase; letter-spacing:.04em; }
  th, td { padding:14px 16px; border-bottom:1px solid #e9edf4; }
  tbody tr:last-child td { border-bottom:0; }
  .group { display:block; font-size:12px; color:#75819a; }
  .passed { color:#167147; font-weight:bold; }
  .failed { color:#b42318; font-weight:bold; }
  .status { font-size:12px; font-weight:bold; white-space:nowrap; }
  .status.pass { color:#167147; } .status.fail { color:#b42318; } .status.neutral { color:#63718a; }
  .note { margin-top:16px; color:#65728a; font-size:13px; }
  @media(max-width:640px) { .metrics { grid-template-columns:repeat(2,minmax(0,1fr)); } }
'@
[System.IO.File]::WriteAllText($cssPath, $css, [System.Text.UTF8Encoding]::new($false))

Write-Output "Browser summary saved to: $OutputHtml"
foreach ($item in $ordered) {
    Write-Output ("{0}: {1} passed, {2} failed, {3} skipped" -f $item.Browser, $item.Passed, $item.Failed, $item.Skipped)
    }