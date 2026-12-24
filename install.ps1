# Установка и обновление СЕК:
#   irm https://raw.githubusercontent.com/OLaNaGOD/sek-install/main/install.ps1 | iex
function Install-Sek {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  $protocol = [Net.ServicePointManager]::SecurityProtocol
  $temp = $null; $fresh = $null; $sek = $null; $started = $false

  function Get-SekNode {
    $found = Get-Command node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $found) { return $null }
    $text = [string](& $found.Source --version)
    if ($text -match '^v(\d+)\.(\d+)' -and [version]"$($Matches[1]).$($Matches[2])" -ge [version]'24.12') { return $found.Source }
    return $null
  }

  try {
    [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12
    $sek = $env:SEK_HOME
    if ([string]::IsNullOrWhiteSpace($sek)) { $sek = Join-Path $env:USERPROFILE '.sek' }
    if ($sek -notmatch '^([A-Za-z]:[\\/]|\\\\)') { throw "SEK_HOME должна быть полным путём, а задано «$sek»." }

    $node = Get-SekNode
    if ($null -eq $node) {
      $answer = Read-Host 'Нужен Node.js 24.12 или новее. Поставить сейчас? [д/Н]'
      $winget = Get-Command winget -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($null -ne $winget -and @('д', 'да', 'y', 'yes') -contains ([string]$answer).Trim().ToLower()) {
        & $winget.Source install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements | Out-Host
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
        $node = Get-SekNode
      }
      if ($null -eq $node) { throw 'Поставьте Node.js 24.12 или новее с https://nodejs.org, откройте новое окно PowerShell и повторите строку.' }
    }

    $temp = Join-Path ([IO.Path]::GetTempPath()) ('sek-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($temp)
    $zip = Join-Path $temp 'sek.zip'
    Write-Host 'Скачиваю СЕК…'
    foreach ($name in 'sek.zip', 'sek.zip.sha256') {
      # SEK_INSTALL_FROM — служебная: взять файлы из папки, а не из сети
      if ($env:SEK_INSTALL_FROM) { [IO.File]::Copy((Join-Path $env:SEK_INSTALL_FROM $name), (Join-Path $temp $name)) }
      else { Invoke-WebRequest -UseBasicParsing "https://github.com/OLaNaGOD/sek-install/releases/latest/download/$name" -OutFile (Join-Path $temp $name) }
    }
    $expected = ([IO.File]::ReadAllText("$zip.sha256").Trim() -split '\s+')[0]
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $expected) { throw 'Загрузка испорчена. Повторите строку.' }

    # сначала во временную папку: оборванный архив не должен оставить следов в папке СЕК
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $unpacked = Join-Path $temp 'app'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unpacked)
    [void][IO.Directory]::CreateDirectory($sek)
    $fresh = Join-Path $sek "app.new-$PID"
    if (Test-Path -LiteralPath $fresh) { Remove-Item -LiteralPath $fresh -Recurse -Force }
    Copy-Item -LiteralPath $unpacked -Destination $fresh -Recurse

    # Start-Process, а не &: вывод под iex перехватывался бы, и вопросы не появились бы в окне
    $started = $true
    $setup = Start-Process -FilePath $node -ArgumentList "`"$fresh\scripts\setup.mjs`"", 'install', "`"$fresh`"" -NoNewWindow -PassThru
    # не -Wait: он ждал бы и программы, которые запустил и оставил работать claude. Handle нужен, чтобы узнать код выхода
    [void]$setup.Handle
    $setup.WaitForExit()
    $global:LASTEXITCODE = $setup.ExitCode
  } catch {
    Write-Host "СЕК не установлен: $($_.Exception.Message)" -ForegroundColor Red
    if (-not $started) { Write-Host 'Ничего не изменено.' }
    $global:LASTEXITCODE = 1
  } finally {
    [Net.ServicePointManager]::SecurityProtocol = $protocol
    foreach ($dir in $temp, $fresh) {
      if ($dir -and (Test-Path -LiteralPath $dir)) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    }
    if ($fresh -and (Test-Path -LiteralPath $sek) -and -not (Get-ChildItem -LiteralPath $sek -Force)) { Remove-Item -LiteralPath $sek -ErrorAction SilentlyContinue }
  }
}
Install-Sek
