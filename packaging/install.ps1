# Installs the latest Next release on Windows: irm <site>/install.ps1 | iex
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $repo = 'https://github.com/codekarta/next'
  $dir = Join-Path ([IO.Path]::GetTempPath()) ("next-" + [guid]::NewGuid())
  New-Item -ItemType Directory -Path $dir | Out-Null
  try {
    $sums = Join-Path $dir 'SHA256SUMS'
    Invoke-WebRequest -UseBasicParsing "$repo/releases/latest/download/SHA256SUMS" -OutFile $sums
    $line = Get-Content $sums | Where-Object { $_ -match '^([0-9a-f]{64})\s+(next-terminal-([0-9.]+)-windows-x64-setup\.exe)$' } | Select-Object -First 1
    if (-not $line) { throw 'No Windows installer found in the latest release.' }
    $null = $line -match '^([0-9a-f]{64})\s+(next-terminal-([0-9.]+)-windows-x64-setup\.exe)$'
    $hash, $file, $version = $Matches[1], $Matches[2], $Matches[3]
    $exe = Join-Path $dir $file
    Write-Host "Downloading $file"
    Invoke-WebRequest -UseBasicParsing "$repo/releases/download/v$version/$file" -OutFile $exe
    if ((Get-FileHash -Algorithm SHA256 $exe).Hash -ne $hash) { throw "Checksum mismatch for $file" }
    Write-Host 'Installing Next into WSL. This can take a few minutes...'
    $proc = Start-Process -FilePath $exe -ArgumentList '/S' -Wait -PassThru
    if ($proc.ExitCode -ne 0) { throw "Installation failed. Check that WSL 2 is set up with Ubuntu as the default distribution (wsl --install)." }
    Write-Host "Installed Next $version. Open Next from the Start menu, or type 'next' in a new terminal."
  } finally {
    Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
  }
}
