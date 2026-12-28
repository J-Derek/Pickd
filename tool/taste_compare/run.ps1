# Usage: tool\taste_compare\run.ps1 [real|more] [-Hidden]
# Reads the keys from scripts\run.ps1 and scripts\keys.local.json and never prints them.
param([string]$Which = 'real', [switch]$Hidden)
$root = Resolve-Path "$PSScriptRoot\..\.."
$text = Get-Content "$root\scripts\run.ps1" -Raw
$defs = [regex]::Matches($text, '--dart-define=["'']?(\w+)=([^\s"''`]+)') | ForEach-Object { "--dart-define=$($_.Groups[1].Value)=$($_.Groups[2].Value)" }
Push-Location $root
try { flutter test "tool/taste_compare/${Which}_test.dart" @defs "--dart-define-from-file=scripts/keys.local.json" "--dart-define=HIDDEN=$($Hidden.IsPresent.ToString().ToLower())" } finally { Pop-Location }
