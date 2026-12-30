; Windows installer. Installs the Linux build of Next into the default WSL 2 distribution.
Unicode true
ManifestDPIAware true
RequestExecutionLevel user
SetCompressor /SOLID lzma

!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"

; NSIS truncates strings over 1024 characters, so PowerShell edits the user PATH.
!macro EditUserPath MODE
  nsExec::ExecToLog `"$WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$INSTDIR\user-path.ps1" ${MODE} "$INSTDIR\bin"`
  Pop $0
!macroend

!define APP "Next"
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\NextTerminal"

Name "${APP} ${VERSION}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\NextTerminal"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${APP}"
VIAddVersionKey "FileDescription" "${APP} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Copyright 2026 Manish Bansal"

!define MUI_ICON "..\next.ico"
!define MUI_UNICON "..\next.ico"
!define MUI_WELCOMEPAGE_TEXT "Next runs on Windows through the Windows Subsystem for Linux (WSL 2).$\r$\n$\r$\nSetup installs Next into your default WSL distribution, which must be Ubuntu or Debian. This can take a few minutes.$\r$\n$\r$\nClick Next to continue."
!define MUI_FINISHPAGE_RUN "$INSTDIR\Next.lnk"
!define MUI_FINISHPAGE_RUN_TEXT "Open Next"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Var Distro
Var Wsl

!macro FindWsl
  StrCpy $Wsl "$WINDIR\System32\wsl.exe"
  ${If} ${RunningX64}
    ${DisableX64FSRedirection}
  ${EndIf}
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "Next needs 64-bit Windows." /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

Section "Install"
  !insertmacro FindWsl
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "wsl-setup.sh"
  File "/oname=next-terminal.deb" "${DEB}"

  DetailPrint "Looking for WSL..."
  nsExec::ExecToStack '"$Wsl" -e printenv WSL_DISTRO_NAME'
  Pop $0
  Pop $Distro
  ${If} $0 != 0
    MessageBox MB_ICONSTOP "WSL is not ready. Open PowerShell as administrator, run 'wsl --install', restart, finish the Ubuntu setup, and then run this installer again." /SD IDOK
    SetErrorLevel 1
    Abort "WSL is not available."
  ${EndIf}
  ; Trim the trailing newline.
  ${Do}
    StrCpy $1 $Distro 1 -1
    ${If} $1 == "$\r"
    ${OrIf} $1 == "$\n"
    ${OrIf} $1 == " "
      StrCpy $Distro $Distro -1
    ${Else}
      ${Break}
    ${EndIf}
  ${Loop}

  DetailPrint "Installing Next into $Distro. This can take a few minutes..."
  nsExec::ExecToLog '"$Wsl" -d $Distro -u root --cd "$PLUGINSDIR" -e sh ./wsl-setup.sh install'
  Pop $0
  ${If} $0 == 10
    MessageBox MB_ICONSTOP "Your default WSL distribution ($Distro) must be Ubuntu or Debian. Run 'wsl --install -d Ubuntu' and 'wsl --set-default Ubuntu', then try again." /SD IDOK
  ${ElseIf} $0 != 0
    MessageBox MB_ICONSTOP "Next could not be installed into $Distro (error $0). Check that WSL 2 is in use and that you are online. The setup log has more detail." /SD IDOK
  ${EndIf}
  ${If} $0 != 0
    SetErrorLevel 1
    Abort "Installation failed."
  ${EndIf}

  SetOutPath "$INSTDIR"
  File "wsl-setup.sh"
  File "..\next.ico"
  ; wslg.exe opens the window without a console.
  StrCpy $2 $Wsl
  ${If} ${FileExists} "$WINDIR\System32\wslg.exe"
    StrCpy $2 "$WINDIR\System32\wslg.exe"
  ${EndIf}
  CreateShortcut "$INSTDIR\Next.lnk" "$2" "-d $Distro --cd ~ -e /usr/bin/next --window" "$INSTDIR\next.ico"
  CreateShortcut "$SMPROGRAMS\Next.lnk" "$2" "-d $Distro --cd ~ -e /usr/bin/next --window" "$INSTDIR\next.ico"

  ; The `next` command for PowerShell and Command Prompt.
  CreateDirectory "$INSTDIR\bin"
  FileOpen $6 "$INSTDIR\bin\next.cmd" w
  FileWrite $6 '@echo off$\r$\n"%SystemRoot%\System32\wsl.exe" -d $Distro -e /usr/bin/next %*$\r$\n'
  FileClose $6
  File "user-path.ps1"
  !insertmacro EditUserPath add

  WriteUninstaller "$INSTDIR\uninstall.exe"
  WriteRegStr HKCU "${KEY}" "DisplayName" "${APP}"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "Publisher" "Manish Bansal"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\next.ico"
  WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${KEY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegStr HKCU "${KEY}" "WslDistro" "$Distro"
  WriteRegDWORD HKCU "${KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  !insertmacro FindWsl
  ReadRegStr $Distro HKCU "${KEY}" "WslDistro"
  ${If} $Distro != ""
    nsExec::ExecToLog '"$Wsl" -d $Distro -u root --cd "$INSTDIR" -e sh ./wsl-setup.sh remove'
    Pop $0
  ${EndIf}
  !insertmacro EditUserPath remove
  Delete "$INSTDIR\user-path.ps1"
  Delete "$INSTDIR\bin\next.cmd"
  RMDir "$INSTDIR\bin"
  Delete "$SMPROGRAMS\Next.lnk"
  Delete "$INSTDIR\Next.lnk"
  Delete "$INSTDIR\wsl-setup.sh"
  Delete "$INSTDIR\next.ico"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${KEY}"
SectionEnd
