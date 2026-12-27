# My Follow-ups 安装 / 更新（Windows）。在 PowerShell 里运行：
#   irm https://squarex1989.github.io/my-follow-ups/install.ps1 | iex
# 下载安装程序，按写死的 sha256 校验，装给当前用户（不要管理员权限）再打开。
& {
  $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'   # 不关掉进度条，5.1 下载会慢很多倍
  $site = if ($env:FU_SITE) { $env:FU_SITE } else { 'https://github.com/squarex1989/my-follow-ups/releases/download/v0.1.0-20261227-153828' }
  $zh = (Get-UICulture).Name -like 'zh*'
  function Say($a, $b) { if ($zh) { Write-Host $a } else { Write-Host $b } }
  function Stop-Here($a, $b) { throw $(if ($zh) { $a } else { $b }) }

  $file = Join-Path ([IO.Path]::GetTempPath()) "My-Follow-ups-Setup-$([Guid]::NewGuid().ToString('N')).exe"
  try {
    if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::OSVersion.Version.Build -lt 17763) { Stop-Here '需要 64 位的 Windows 10（1809）或更新的版本' 'Needs 64-bit Windows 10 (1809) or later' }
    Say '下载 My Follow-ups 0.1.0（127 MB）…' 'Downloading My Follow-ups 0.1.0 (127 MB)…'
    $url = "$site/My-Follow-ups-Setup.exe"
    try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file } catch { Stop-Here '下载失败，请检查网络后重试。' 'Download failed. Check your connection and try again.' }
    $read = [IO.File]::OpenRead($file)   # 不用 Get-FileHash：从 PowerShell 7 里开的 5.1 找不到它
    try { $sum = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($read)) -replace '-' } finally { $read.Dispose() }
    if ($sum -ne 'c157f15de4eae53ec58ec25906ca813b33b4bffa62f937f0853625ceac82ea45') { Stop-Here '下载的安装程序校验对不上，过一会儿再试' 'The installer failed its checksum. Try again in a moment.' }
    Say '安装…' 'Installing…'
    $p = Start-Process -FilePath $file -ArgumentList '/S', '/launch' -PassThru; $null = $p.Handle; $p.WaitForExit()   # 不用 -Wait：它连打开的 app 也一起等
    if ($p.ExitCode -ne 0) { Stop-Here "没装成（$($p.ExitCode)），原因在 $env:LOCALAPPDATA\FollowUps\setup.log" "Couldn't install ($($p.ExitCode)). See $env:LOCALAPPDATA\FollowUps\setup.log" }
    Say '装好了，已经打开' 'Installed and open'
  } catch { Write-Host "✗ $($_.Exception.Message)" -ForegroundColor Red }
  finally { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
}
