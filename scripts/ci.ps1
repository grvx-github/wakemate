# One-command loop for Windows + VS Code: push, wait for the Mac build in GitHub Actions,
# then download screenshots and (on failure) the compiler errors.
# Prereqs: git, GitHub CLI (`winget install GitHub.cli`, then `gh auth login`), a pushed repo.
param([string]$Message = "Update")

git add -A
git commit -m $Message 2>$null
git push
if ($LASTEXITCODE -ne 0) { Write-Error "git push failed"; exit 1 }

Start-Sleep -Seconds 8
$id = gh run list --limit 1 --json databaseId --jq ".[0].databaseId"
Write-Host "Watching run $id ..."
gh run watch $id --exit-status
$ok = ($LASTEXITCODE -eq 0)

if (Test-Path ci-results) { Remove-Item ci-results -Recurse -Force }
gh run download $id --dir ci-results
if (-not $ok) {
    gh run view $id --log-failed | Out-File ci-failure.log -Encoding utf8
    Write-Host "FAILED. Compiler/test errors are in ci-failure.log (paste them to Claude to fix)."
} else {
    Write-Host "PASSED. Screenshots are in ci-results\results\shots"
}
