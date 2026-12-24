# Удаление СЕК (документы и данные остаются):
#   irm https://raw.githubusercontent.com/OLaNaGOD/sek-install/main/uninstall.ps1 | iex
function Uninstall-Sek {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  try {
    $sek = $env:SEK_HOME
    if ([string]::IsNullOrWhiteSpace($sek)) { $sek = Join-Path $env:USERPROFILE '.sek' }
    $app = Join-Path $sek 'app'
    $old = Join-Path $sek 'app.old'
    # обновление могло оборваться между двумя переименованиями
    if (-not (Test-Path -LiteralPath $app) -and (Test-Path -LiteralPath $old)) { Move-Item -LiteralPath $old -Destination $app }
    if (-not (Test-Path -LiteralPath $app)) {
      Write-Host 'СЕК не установлен.'
      $global:LASTEXITCODE = 0
      return
    }
    $node = Get-Command node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $node) { throw 'Нужен Node.js: поставьте его с https://nodejs.org и повторите строку.' }
    $setup = Start-Process -FilePath $node.Source -ArgumentList "`"$app\scripts\setup.mjs`"", 'uninstall' -NoNewWindow -PassThru
    [void]$setup.Handle
    $setup.WaitForExit()
    $global:LASTEXITCODE = $setup.ExitCode
    if ($setup.ExitCode -ne 0) { return }
    foreach ($dir in $app, $old) {
      if (Test-Path -LiteralPath $dir) {
        try { Remove-Item -LiteralPath $dir -Recurse -Force } catch { throw "папка $dir занята, удалите её вручную. Остальное уже убрано." }
      }
    }
  } catch {
    Write-Host "Удаление не закончено: $($_.Exception.Message)" -ForegroundColor Red
    $global:LASTEXITCODE = 1
  }
}
Uninstall-Sek
