[CmdletBinding()]
param(
  [ValidateSet("Adr", "Readme", "Claims", "All")]
  [string]$Scope = "All"
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location -LiteralPath $repoRoot

$auditPath = "docs/audit-report.md"
$adrPath = "docs/adr/0010-judgment-is-proof.md"
$adr011Path = "docs/adr/0011-post-0.0.4-evolution.md"
$readmePath = "README.md"
$claimsPath = "docs/claim-closure.md"

function Read-Required {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path)) {
    throw "CLAIM-ANCHOR RED: missing file $Path"
  }
  Get-Content -Raw -LiteralPath $Path
}

function Assert-Contains {
  param([string]$Text, [string]$Needle, [string]$Label)
  if (-not $Text.Contains($Needle)) {
    throw "CLAIM-ANCHOR RED: [$Label] missing literal: $Needle"
  }
}

function Assert-NotContains {
  param([string]$Text, [string]$Needle, [string]$Label)
  if ($Text.Contains($Needle)) {
    throw "CLAIM-ANCHOR RED: [$Label] forbidden literal present: $Needle"
  }
}

function Assert-Match {
  param([string]$Text, [string]$Pattern, [string]$Label)
  if (-not [regex]::IsMatch($Text, $Pattern)) {
    throw "CLAIM-ANCHOR RED: [$Label] missing pattern: $Pattern"
  }
}

function Get-Section {
  param([string]$Text, [string]$Start, [string]$End)
  $startIndex = $Text.IndexOf($Start)
  if ($startIndex -lt 0) {
    throw "CLAIM-ANCHOR RED: missing section $Start"
  }
  $contentStart = $startIndex + $Start.Length
  if ([string]::IsNullOrEmpty($End)) {
    return $Text.Substring($contentStart)
  }
  $endIndex = $Text.IndexOf($End, $contentStart)
  if ($endIndex -lt 0) {
    throw "CLAIM-ANCHOR RED: missing section terminator $End"
  }
  return $Text.Substring($contentStart, $endIndex - $contentStart)
}

function Assert-ReplayableSection {
  param([string]$Section, [string]$Label)
  Assert-Contains $Section "moon test" "$Label replay command"
  Assert-Contains $Section '$LASTEXITCODE' "$Label exit-code guard"
}

function Assert-NoForbiddenShell {
  param([string]$Text, [string]$Label)
  $legacyShell = "c" + "md /c"
  $batchSuffix = "." + "b" + "at"
  $commandSuffix = "." + "c" + "md"
  $andToken = -join ([char]38, [char]38)
  $orToken = -join ([char]124, [char]124)
  Assert-NotContains $Text $legacyShell "$Label shell trace"
  Assert-NotContains $Text $batchSuffix "$Label batch trace"
  Assert-NotContains $Text $commandSuffix "$Label command trace"
  Assert-NotContains $Text $andToken "$Label command chaining"
  Assert-NotContains $Text $orToken "$Label command chaining"
}

$audit = Read-Required $auditPath
Assert-Contains $audit 'affine_image' 'audit affine evidence'
Assert-Contains $audit '| 仿射带证对账（hull_safe） |' 'audit affine row 45'
$auditLines = Get-Content -LiteralPath $auditPath
$auditAnchors = @(
  @{ Line = 58; Needle = "| κ 上界带证接受（KBoundEnclosure） | 接受证书 30/30；κ-bound 30/30；naive 一致 30/30；以 naive 为准降级 0 | 43 |" },
  @{ Line = 59; Needle = "| κ 下界附证（KappaLowerCertificate） | 接受证书 kappa_lower 30/30；重放一致 30/30；缺失 0 | 44 |" },
  @{ Line = 60; Needle = "| 仿射带证对账（hull_safe） | 签发 27/27；附证 27/27；缺失 0；重放 27/27；naive 一致 27/27；收紧 27/27；拒绝 0；负对照 9/9 拒 | 45 |" },
  @{ Line = 61; Needle = '| κ 严格下界（拒绝侧无证书；接受侧仅附证） | 终态 0/30；advice 30/30；`certificate=None` 30/30 | 42 |' },
  @{ Line = 67; Needle = '| `unproven_terminal` | 0/480（必须为 0） | 50 |' },
  @{ Line = 68; Needle = '| `misaligned_paths` | 0/480（必须为 0） | 51 |' },
  @{ Line = 69; Needle = "| 恶意供盒 × 近真候选 | 240 例，误杀 0 | 52 |" },
  @{ Line = 70; Needle = '| 调用方对抗语料 | 240 例，`false_kills=0`，`replayable_assignments=240` | 53 |' },
  @{ Line = 87; Needle = "| 仿射 product 命中 | 10000000/0 | 60 |" },
  @{ Line = 88; Needle = "| 仿射 power 命中 | 100000/0 | 60 |" },
  @{ Line = 90; Needle = '| `fallback_active` | 1779（product 795 + power 984） | 54、61 |' },
  @{ Line = 95; Needle = '| 残差余量（`B6 seed=2026120907`） | `undercounts=0`；`margin_violations=0`' },
  @{ Line = 97; Needle = "| 区间核边界穷举 | checked=23；violations=0 | 64 |" },
  @{ Line = 98; Needle = '| B5 旧命中回归 | `outside=false`；`permanent_fixture=true`；seed=2026128713 sample=14695 | 65 |' },
  @{ Line = 99; Needle = "| 见证语料仿射/朴素宽度比中位数 | 0.999996643360193 | 81 |" },
  @{ Line = 164; Needle = '| `src/radius` | 8 | 67 |' },
  @{ Line = 172; Needle = "| 合计 | 21 | 75 |" }
)

foreach ($anchor in $auditAnchors) {
  if ($anchor.Line -lt 1 -or $anchor.Line -gt $auditLines.Count) {
    throw "CLAIM-ANCHOR RED: audit line $($anchor.Line) is out of range"
  }
  if (-not $auditLines[$anchor.Line - 1].Contains($anchor.Needle)) {
    throw "CLAIM-ANCHOR RED: audit line $($anchor.Line) no longer contains $($anchor.Needle)"
  }
}

$replayFiles = @(
  "src/verification/judgment_test.mbt",
  "src/verification/affine_adversarial_test.mbt",
  "src/verification/rejection_regression_test.mbt",
  "src/verification/affine_residual_margin_test.mbt",
  "src/verification/kappa_bound_test.mbt",
  "src/verification/kappa_lower_advisory_test.mbt",
  "src/verification/kappa_boundary_test.mbt",
  "src/verification/affine_certificate_backend_test.mbt",
  "src/verification/kappa_lower_test.mbt"
)

foreach ($path in $replayFiles) {
  if (-not (Test-Path -LiteralPath $path)) {
    throw "CLAIM-ANCHOR RED: replay target missing $path"
  }
}

function Test-Adr {
  $adr = Read-Required $adrPath
  Assert-Contains $adr "# ADR-0010" "adr title"
  Assert-Match $adr "(?s)## Status\s+Accepted, 2026-12-10\." "adr status"
  foreach ($heading in @("## Context", "## Decision", "## Consequences", "## Validation")) {
    Assert-Contains $adr $heading "adr heading"
  }
  $decision = Get-Section $adr "## Decision" "## Consequences"
  Assert-Contains $decision "Proof" "adr decision proof"
  Assert-Contains $decision "NotVerifiable" "adr decision not-verifiable"
  foreach ($forbidden in @("Accepted", "Rejected", "NoContradictionFound", "NotVerifiableFromResidual")) {
    Assert-NotContains $decision $forbidden "adr decision third verdict"
  }
  $validation = Get-Section $adr "## Validation" ""
  foreach ($needle in @(
    "unproven_terminal=0",
    "misaligned_paths=0",
    "cases=480",
    "10,000,000",
    "100,000",
    "10,500,000",
    "fallback_active=1779",
    "B5 frozen_outside=false",
    "B6 checked=145",
    "independent_checked=1000",
    "unrounded_undercounts=513",
    "margin_violations=0",
    "explicit=true"
  )) {
    Assert-Contains $validation $needle "adr validation number"
  }
  $historicalReplayFiles = @(
    "src/verification/judgment_test.mbt",
    "src/verification/affine_adversarial_test.mbt",
    "src/verification/rejection_regression_test.mbt",
    "src/verification/affine_residual_margin_test.mbt",
    "src/verification/kappa_bound_test.mbt",
    "src/verification/kappa_lower_advisory_test.mbt",
    "src/verification/kappa_boundary_test.mbt"
  )
  foreach ($command in $historicalReplayFiles) {
    Assert-Contains $validation $command "adr historical replay target"
  }
  foreach ($seed in @("2026120905", "2026121001", "2026121002", "2026128713", "2026120907", "2026121101")) {
    Assert-Contains $validation $seed "adr seed"
  }
  foreach ($line in @(":116", ":117", ":118", ":119", ":120", ":121", ":122", ":123", ":124", ":126", ":132", ":133", ":134", ":137", ":147")) {
    Assert-Contains $validation ("docs/audit-report.md" + $line) "adr audit row"
  }
  Assert-ReplayableSection $validation "adr validation"
  Assert-Contains $adr "certificate=None" "adr historical kappa lower boundary"
  Assert-Contains $adr "κ 上界已带证 / κ 下界仍 advisory-only" "adr historical kappa P5 boundary"
  Assert-Contains $adr "KBoundEnclosure" "adr historical kappa upper certificate"
  Assert-Contains $adr "advisory-only" "adr historical affine boundary"
  Assert-Contains $adr "naive 重放" "adr historical naive replay boundary"
  Assert-Contains $adr "Superseded in part by ADR-0011" "adr 0010 superseded marker"
  Assert-NoForbiddenShell $adr "adr"
  $adr011 = Read-Required $adr011Path
  Assert-Contains $adr011 "# ADR-0011" "adr 0011 title"
  Assert-Match $adr011 "(?s)## Status\s+Accepted, 2026-12-15\." "adr 0011 status"
  foreach ($heading in @("## Context", "## Decision", "## Consequences")) {
    Assert-Contains $adr011 $heading "adr 0011 heading"
  }
  foreach ($needle in @(
    "KappaLowerCertificate",
    "affine_image",
    "hull_safe",
    "formal-verify",
    "137 行",
    "第 45 行",
    "next_up_bridge",
    "float_hull_bridge",
    "affine_certificate_backend_test.mbt",
    "kappa_lower_test.mbt"
  )) {
    Assert-Contains $adr011 $needle "adr 0011 current claim"
  }
  Assert-NoForbiddenShell $adr011 "adr 0011"
  Write-Output "CLAIM-ANCHOR ADR PASS"
}

function Test-Readme {
  $readme = Read-Required $readmePath
  $sectionStart = $readme.IndexOf("## 三条承重性质")
  $motivationStart = $readme.IndexOf("## 为什么需要它")
  if ($sectionStart -lt 0 -or $motivationStart -lt 0 -or $sectionStart -gt $motivationStart) {
    throw "CLAIM-ANCHOR RED: README machine-properties section is missing or not at the top"
  }
  $section = $readme.Substring($sectionStart, $motivationStart - $sectionStart)
  Assert-Contains $section "unproven_terminal = 0/480" "readme property 1 unproven"
  Assert-Contains $section "misaligned_paths = 0/480" "readme property 1 misaligned"
  Assert-Contains $section "Proven(Proof)" "readme property 1 proof"
  Assert-Contains $section "NotVerifiable(advice)" "readme property 1 not-verifiable"
  Assert-Contains $section "10000000/0" "readme property 2 product"
  Assert-Contains $section "100000/0" "readme property 2 power"
  Assert-Contains $section "fallback_active = 1779" "readme property 2 fallback"
  Assert-Contains $section "outside = false" "readme property 2 b5"
  Assert-Contains $section "hull_safe" "readme property 2 hull safe"
  Assert-Contains $section "证书重放固定 naive" "readme property 2 naive replay"
  Assert-Contains $section "(1+ε)" "readme property 3 margin"
  Assert-Contains $section "γ_n" "readme property 3 gamma"
  Assert-Contains $section "undercounts = 0" "readme property 3 undercount"
  Assert-Contains $section "margin_violations = 0" "readme property 3 violations"
  Assert-Contains $section "explicit_margin_cases = 145" "readme property 3 explicit cases"
  Assert-Contains $section "unrounded_undercounts = 513" "readme property 3 unrounded"
  Assert-Contains $section "moon test" "readme property replay command"
  Assert-Contains $section "src/verification/audit_master_test.mbt" "readme property replay target"
  Assert-Contains $section "docs/audit-report.md" "readme property audit row"
  Assert-Contains $section "审计锚点" "readme property audit anchor"
  Assert-Contains $section "§6「复现附录 A–G」" "readme property audit appendix"
  Assert-NoForbiddenShell $section "readme"
  $boundary = Get-Section $readme "## 已知边界与如实声明" "## 文档索引"
  Assert-Contains $readme '审计表第 45 行记录仿射带证对账（`hull_safe`）' "readme affine audit row 45"
  Assert-Contains $boundary "affine_image" "readme affine evidence boundary"
  Assert-Contains $boundary "KBoundEnclosureCertificate" "readme kappa upper certificate"
  Assert-Contains $boundary "KappaLowerCertificate" "readme kappa lower certificate"
  Assert-Contains $boundary "hull_safe" "readme affine boundary"
  Assert-Contains $boundary "naive 接受重放" "readme naive replay boundary"
  Assert-Contains $boundary "next_up_bridge" "readme formal bridge boundary"
  Assert-Contains $boundary "Windows 本地" "readme windows boundary"
  Assert-Contains $boundary "lim_shared_2sym" "readme lim shared boundary"
  Assert-Contains $readme "formal-verify" "readme formal-verify job"
  Assert-Contains $readme "z3-5.5.0" "readme z3 release"
  Assert-NoForbiddenShell $boundary "readme boundary"
  Write-Output "CLAIM-ANCHOR README PASS"
}

function Test-Claims {
  $claims = Read-Required $claimsPath
  $c1 = Get-Section $claims "## 驳回一" "## 驳回二"
  $c2 = Get-Section $claims "## 驳回二" "## 驳回三"
  $c3 = Get-Section $claims "## 驳回三" ""
  foreach ($part in @($c1, $c2, $c3)) {
    Assert-Contains $part "驳回要点" "claim denial quote"
    Assert-Contains $part "机器事实" "claim machine fact"
    Assert-Contains $part "审计表" "claim audit row"
    Assert-Contains $part "docs/audit-report.md" "claim audit line"
    Assert-ReplayableSection $part "claim"
    Assert-Contains $part "剩余边界" "claim remaining boundary"
  }
  Assert-Contains $c1 "10,500,000" "claim affine total"
  Assert-Contains $c1 "0 命中" "claim affine zero hits"
  Assert-Contains $c1 "hull_safe" "claim affine boundary"
  Assert-Contains $c1 "证书重放固定 naive" "claim naive replay"
  Assert-Contains $c2 "B6 checked=145" "claim residual checked"
  Assert-Contains $c2 "unrounded_undercounts=513" "claim residual undercount"
  Assert-Contains $c2 "explicit=true" "claim residual explicit"
  Assert-Contains $c3 "unproven_terminal=0" "claim unproven"
  Assert-Contains $c3 "misaligned_paths=0" "claim misaligned"
  Assert-Contains $c3 "cases=480" "claim cases"
  Assert-Contains $c3 "拒绝侧零改动" "claim kappa lower boundary"
  Assert-Contains $c3 "κ 上界带证；κ 下界只附证、不触发拒绝" "claim kappa P5 boundary"
  Assert-Contains $c3 "KBoundEnclosure" "claim kappa upper certificate"
  Assert-Contains $c3 "KappaLowerCertificate" "claim kappa lower certificate"
  foreach ($seed in @("2026120905", "2026121001", "2026121002", "2026128713", "2026120907", "2026121101")) {
    Assert-Contains $claims $seed "claim seed"
  }
  Assert-NoForbiddenShell $claims "claims"
  Write-Output "CLAIM-ANCHOR CLAIMS PASS"
}

if ($Scope -eq "Adr" -or $Scope -eq "All") { Test-Adr }
if ($Scope -eq "Readme" -or $Scope -eq "All") { Test-Readme }
if ($Scope -eq "Claims" -or $Scope -eq "All") { Test-Claims }

Write-Output "CLAIM-ANCHOR PASS scope=$Scope audit_rows=$($auditAnchors.Count)"
exit 0
