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
$auditLines = Get-Content -LiteralPath $auditPath
$auditAnchors = @(
  @{ Line = 116; Needle = "κ 严格下界（advisory-only，拒绝路径=0）" },
  @{ Line = 117; Needle = "κ 上界带证接受（KBoundEnclosure）" },
  @{ Line = 118; Needle = "checked=8；violations=0" },
  @{ Line = 119; Needle = "4/4（乘积溢出/贴边、Neumann 不收敛、逆算子奇异、κ 下界误用）" },
  @{ Line = 120; Needle = "samples=240；invalid=160；invalid_certificates=0；unsafe_accepts=0" },
  @{ Line = 121; Needle = "seed=2026121002 index=0" },
  @{ Line = 122; Needle = "unproven_terminal | 0/480" },
  @{ Line = 123; Needle = "misaligned_paths | 0/480" },
  @{ Line = 124; Needle = "恶意供盒 × 近真候选 | malicious_box | 240 / 误杀 0" },
  @{ Line = 126; Needle = "语料族 | 相关符号" },
  @{ Line = 132; Needle = "仿射有效性 | product / power 命中" },
  @{ Line = 133; Needle = "clip 退化" },
  @{ Line = 134; Needle = "残差余量 | undercounts" },
  @{ Line = 137; Needle = "B5 旧命中回归 | frozen_outside=false" },
  @{ Line = 147; Needle = "形式化 | 合计 | 21 goals proved" }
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
  "src/verification/kappa_boundary_test.mbt"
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
  foreach ($command in $replayFiles) {
    Assert-Contains $validation $command "adr replay target"
  }
  foreach ($seed in @("2026120905", "2026121001", "2026121002", "2026128713", "2026120907", "2026121101")) {
    Assert-Contains $validation $seed "adr seed"
  }
  foreach ($line in @(":116", ":117", ":118", ":119", ":120", ":121", ":122", ":123", ":124", ":126", ":132", ":133", ":134", ":137", ":147")) {
    Assert-Contains $validation ("docs/audit-report.md" + $line) "adr audit row"
  }
  Assert-ReplayableSection $validation "adr validation"
  Assert-Contains $adr "certificate=None" "adr kappa lower boundary"
  Assert-Contains $adr "κ 上界已带证 / κ 下界仍 advisory-only" "adr kappa P5 boundary"
  Assert-Contains $adr "KBoundEnclosure" "adr kappa upper certificate"
  Assert-Contains $adr "advisory-only" "adr affine boundary"
  Assert-Contains $adr "naive 重放" "adr naive replay boundary"
  Assert-NoForbiddenShell $adr "adr"
  Write-Output "CLAIM-ANCHOR ADR PASS"
}

function Test-Readme {
  $readme = Read-Required $readmePath
  $sectionStart = $readme.IndexOf("## 三条机器可查性质")
  $motivationStart = $readme.IndexOf("## 动机")
  if ($sectionStart -lt 0 -or $motivationStart -lt 0 -or $sectionStart -gt $motivationStart) {
    throw "CLAIM-ANCHOR RED: README machine-properties section is missing or not at the top"
  }
  $section = $readme.Substring($sectionStart, $motivationStart - $sectionStart)
  $sec1 = Get-Section $section "### 1. 判决即证明" "### 2. 包围有效性"
  $sec2 = Get-Section $section "### 2. 包围有效性" "### 3. 残差有显式余量"
  $sec3 = Get-Section $section "### 3. 残差有显式余量" "### 边界"
  Assert-Contains $sec1 "unproven_terminal=0 / misaligned_paths=0（cases=480）" "readme property 1"
  Assert-Contains $sec1 "Proof" "readme property 1 proof"
  Assert-Contains $sec1 "NotVerifiable" "readme property 1 not-verifiable"
  Assert-Contains $sec2 "10,500,000" "readme property 2 total"
  Assert-Contains $sec2 "product 10,000,000/0" "readme property 2 product"
  Assert-Contains $sec2 "power 100,000/0" "readme property 2 power"
  Assert-Contains $sec2 "fallback_active=1779" "readme property 2 fallback"
  Assert-Contains $sec2 "B5 frozen_outside=false" "readme property 2 b5"
  Assert-Contains $sec3 "(1+ε)" "readme property 3 margin"
  Assert-Contains $sec3 "γ_n" "readme property 3 gamma"
  Assert-Contains $sec3 "B6 checked=145" "readme property 3 b6"
  Assert-Contains $sec3 "checked=1000" "readme property 3 wp3"
  Assert-Contains $sec3 "unrounded_undercounts=513" "readme property 3 undercount"
  Assert-Contains $sec3 "margin_violations=0" "readme property 3 violations"
  Assert-Contains $sec3 "explicit=true" "readme property 3 explicit"
  foreach ($part in @($sec1, $sec2, $sec3)) {
    Assert-ReplayableSection $part "readme property"
    Assert-Contains $part "docs/audit-report.md:" "readme property audit row"
    Assert-Contains $part "审计锚点" "readme property audit anchor"
  }
  Assert-Contains $sec1 "src/verification/judgment_test.mbt" "readme property 1 command"
  Assert-Contains $sec2 "src/verification/affine_adversarial_test.mbt" "readme property 2 aa command"
  Assert-Contains $sec2 "src/verification/rejection_regression_test.mbt" "readme property 2 b5 command"
  Assert-Contains $sec3 "src/verification/rejection_regression_test.mbt" "readme property 3 b6 command"
  Assert-Contains $sec3 "src/verification/affine_residual_margin_test.mbt" "readme property 3 wp3 command"
  foreach ($line in @(":116", ":117", ":118", ":119", ":120", ":121", ":122", ":123", ":124", ":126", ":132", ":133", ":134", ":137", ":147")) {
    Assert-Contains $section ("docs/audit-report.md" + $line) "readme audit row"
  }
  Assert-Contains $section "Z3 5.5.0" "readme formal boundary"
  Assert-Contains $section "certificate=None" "readme kappa lower boundary"
  Assert-Contains $section "κ 上界已带证 / κ 下界仍 advisory-only" "readme kappa P5 boundary"
  Assert-Contains $section "KBoundEnclosure" "readme kappa upper certificate"
  Assert-Contains $section "advisory-only" "readme affine boundary"
  Assert-Contains $section "naive 重放" "readme naive replay boundary"
  Assert-NoForbiddenShell $section "readme"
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
    Assert-Contains $part "docs/audit-report.md:" "claim audit line"
    Assert-ReplayableSection $part "claim"
    Assert-Contains $part "剩余边界" "claim remaining boundary"
  }
  Assert-Contains $c1 "10,500,000" "claim affine total"
  Assert-Contains $c1 "0 命中" "claim affine zero hits"
  Assert-Contains $c1 "advisory-only" "claim affine boundary"
  Assert-Contains $c1 "naive 重放" "claim naive replay"
  Assert-Contains $c2 "B6 checked=145" "claim residual checked"
  Assert-Contains $c2 "unrounded_undercounts=513" "claim residual undercount"
  Assert-Contains $c2 "explicit=true" "claim residual explicit"
  Assert-Contains $c3 "unproven_terminal=0" "claim unproven"
  Assert-Contains $c3 "misaligned_paths=0" "claim misaligned"
  Assert-Contains $c3 "cases=480" "claim cases"
  Assert-Contains $c3 "certificate=None" "claim kappa lower boundary"
  Assert-Contains $c3 "κ 上界已带证 / κ 下界仍 advisory-only" "claim kappa P5 boundary"
  Assert-Contains $c3 "KBoundEnclosure" "claim kappa upper certificate"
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
