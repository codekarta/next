$ErrorActionPreference = 'Stop'

$uninstaller = Join-Path $env:LOCALAPPDATA 'Programs\NextTerminal\uninstall.exe'
if (Test-Path $uninstaller) {
  $packageArgs = @{
    packageName    = $env:ChocolateyPackageName
    fileType       = 'exe'
    file           = $uninstaller
    silentArgs     = '/S'
    validExitCodes = @(0)
  }
  Uninstall-ChocolateyPackage @packageArgs
} else {
  Write-Warning 'Next Terminal is already uninstalled.'
}
