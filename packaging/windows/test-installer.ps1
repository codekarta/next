# Tests the Windows installer on a CI runner.
#   test-installer.ps1 setup
#   test-installer.ps1 fetch <version>
#   test-installer.ps1 test <version> <installer.exe>
param(
  [Parameter(Mandatory)][ValidateSet('setup', 'fetch', 'test')][string]$Step,
  [string]$Version,
  [string]$Installer
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$env:WSL_UTF8 = '1'

$distro = 'Ubuntu-24.04'
$image = 'ubuntu-noble-wsl-amd64-wsl.rootfs.tar.gz'
$imageUrl = "https://cloud-images.ubuntu.com/wsl/releases/24.04/20240423/$image"
$imageSha = '8251e27ffff381a4af5f41dcb94d867de3e0d9774a9241908ab34555d99315ea'
$work = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { $env:TEMP }

$appDir = Join-Path $env:LOCALAPPDATA 'Programs\NextTerminal'
$binDir = Join-Path $appDir 'bin'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Next.lnk'
$regKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\NextTerminal'

function Assert($condition, [string]$message) {
  if (-not $condition) { throw "Check failed: $message" }
  Write-Host "ok: $message"
}

function Invoke-Wsl {
  $out = & wsl.exe @args
  if ($LASTEXITCODE -ne 0) { throw "wsl $($args -join ' ') exited with ${LASTEXITCODE}: $out" }
  "$(@($out) -join "`n")".Trim()
}

function Invoke-Installer([string]$exe, [string[]]$arguments) {
  $proc = Start-Process -FilePath $exe -ArgumentList $arguments -PassThru
  $null = $proc.Handle # Keeps the exit code readable after the process ends.
  if (-not $proc.WaitForExit(15 * 60 * 1000)) {
    $proc.Kill()
    throw "$exe did not finish within 15 minutes"
  }
  Assert ($proc.ExitCode -eq 0) "$([IO.Path]::GetFileName($exe)) exited with code $($proc.ExitCode)"
}

function Get-PathEntries {
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
  $path = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
  $key.Close()
  @($path -split ';' | Where-Object { $_ -eq $binDir }).Count
}

function Initialize-Wsl {
  & wsl.exe --version
  Invoke-Wsl --set-default-version 2 | Out-Null
  $file = Join-Path $work $image
  & curl.exe -fsSL --retry 3 -o $file $imageUrl
  Assert ($LASTEXITCODE -eq 0) 'downloaded the Ubuntu image'
  Assert ((Get-FileHash -Algorithm SHA256 $file).Hash -eq $imageSha) 'Ubuntu image checksum matches'
  $dir = Join-Path $work 'wsl'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  Invoke-Wsl --import $distro $dir $file --version 2 | Out-Null
  Invoke-Wsl --set-default $distro | Out-Null
  Remove-Item $file
  Write-Host "WSL kernel: $(Invoke-Wsl -e uname -r)"
}

# Returns nothing on a failed request, so a brief API error does not fail the release.
function Get-GitHub([string]$path) {
  $json = & gh api $path
  if ($LASTEXITCODE -ne 0) { return $null }
  ($json -join "`n") | ConvertFrom-Json
}

# Waits for the Linux job in this run, which builds at the same time.
function Wait-Installer {
  $run = "repos/$env:GITHUB_REPOSITORY/actions/runs/$env:GITHUB_RUN_ID"
  $dest = Join-Path $work 'dist'
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  while ($true) {
    # Read the job first, so an artifact uploaded just before it ended is still seen.
    $jobs = Get-GitHub "$run/jobs?per_page=100"
    $artifacts = Get-GitHub "$run/artifacts?name=installers-linux"
    if ($jobs -and $artifacts) {
      if (@($artifacts.artifacts).Count -gt 0) { break }
      # Only one of these two jobs runs; the other is reported as skipped.
      $job = @($jobs.jobs | Where-Object { ($_.name -like '*build-linux' -or $_.name -like '*reuse-linux') -and $_.conclusion -ne 'skipped' }) | Select-Object -Last 1
      if ($job -and $job.status -eq 'completed') { throw "The Linux build ended without installers ($($job.conclusion))" }
    }
    Start-Sleep -Seconds 20
  }
  & gh run download $env:GITHUB_RUN_ID --repo $env:GITHUB_REPOSITORY --name installers-linux --dir $dest
  Assert ($LASTEXITCODE -eq 0) 'downloaded the installers from the Linux build'
  Assert (Test-Path (Join-Path $dest "next-terminal-$Version-windows-x64-setup.exe")) 'Windows installer is present'
}

function Test-Installed {
  $entry = Get-ItemProperty $regKey
  Assert ($entry.DisplayVersion -eq $Version) "registered version is $Version"
  Assert ($entry.WslDistro -eq $distro) "installed into $distro"
  Assert (Test-Path $shortcut) 'Start menu shortcut exists'
  $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
  Assert ($link.TargetPath -match '\\wslg?\.exe$') "shortcut opens WSL ($($link.TargetPath))"
  Assert ($link.Arguments -eq "-d $distro --cd ~ -e /usr/bin/next --window") 'shortcut starts the Next window'
  Assert ((Get-PathEntries) -eq 1) 'next is on the user PATH once'
  $out = (& (Join-Path $binDir 'next.cmd') --version | Out-String).Trim()
  Assert ($out -eq "next $Version") "next --version prints '$out'"
  $out = Invoke-Wsl -e /opt/next-terminal/.blood/bin/next --version
  Assert ($out -eq "next $Version") "the window binary reports '$out'"
}

function Test-Installer {
  if ((Test-Path $regKey) -or (Test-Path $appDir)) { throw 'Next is already installed here; refusing to overwrite it.' }
  $exe = (Resolve-Path $Installer).Path

  Write-Host 'Installing'
  Invoke-Installer $exe @('/S')
  Test-Installed

  Write-Host 'Uninstalling'
  # _?= runs the uninstaller in place, so its exit code and timing are reliable.
  Invoke-Installer (Join-Path $appDir 'uninstall.exe') @('/S', "_?=$appDir")
  Assert (-not (Test-Path $regKey)) 'uninstall entry is removed'
  Assert (-not (Test-Path $shortcut)) 'Start menu shortcut is removed'
  Assert (-not (Test-Path $binDir)) 'next command is removed'
  Assert ((Get-PathEntries) -eq 0) 'next is removed from the user PATH'
  # dpkg deletes /opt once it is empty, so only look in /usr/bin.
  $left = Invoke-Wsl -e find /usr/bin -maxdepth 1 -name next
  Assert (-not $left) 'Next is removed from WSL'
}

try {
  switch ($Step) {
    'setup' { Initialize-Wsl }
    'fetch' { Wait-Installer }
    'test' { Test-Installer }
  }
} catch {
  # Shows the reason on the run summary.
  Write-Host "::error::$(("$($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))") -replace '\r?\n', ' ')"
  throw
}
