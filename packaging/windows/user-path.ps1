# Adds or removes a folder in the user's PATH, keeping %VARIABLES% unexpanded.
param([string]$Mode, [string]$Dir)
$ErrorActionPreference = 'Stop'
$key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', $true)
$current = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
$parts = @($current -split ';' | Where-Object { $_ -and $_ -ne $Dir })
if ($Mode -eq 'add') { $parts += $Dir }
$key.SetValue('Path', ($parts -join ';'), 'ExpandString')
$key.Close()
# Setting any variable through .NET notifies running programs of the change.
[Environment]::SetEnvironmentVariable('NEXT_TERMINAL_REFRESH', '1', 'User')
[Environment]::SetEnvironmentVariable('NEXT_TERMINAL_REFRESH', $null, 'User')
