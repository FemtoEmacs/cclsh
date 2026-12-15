; CCLSH installer for Windows, built by .github/workflows/windows.yml.
; A per-user installation: no administrator rights, files under
; %LOCALAPPDATA%\Programs\CCLSH, a Start menu entry, and the bin folder
; added to the user's PATH. The uninstaller removes exactly what was
; installed and restores PATH; it never touches the user's ~/.cclshrc.
Unicode true
!include "MUI2.nsh"
!ifndef CCLSH_VERSION
!error "Supply /DCCLSH_VERSION=<contents of VERSION>"
!endif
Name "CCLSH ${CCLSH_VERSION}"
OutFile "..\build\windows\${CCLSH_VERSION}-windows-amd64-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\CCLSH"
RequestExecutionLevel user
SetCompressor /SOLID lzma
!define MUI_ABORTWARNING
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CCLSH"
Section "CCLSH"
 SetOutPath "$INSTDIR"
 File /r "..\build\windows\stage\*.*"
 WriteUninstaller "$INSTDIR\Uninstall.exe"
 CreateDirectory "$SMPROGRAMS\CCLSH"
 CreateShortcut "$SMPROGRAMS\CCLSH\CCLSH.lnk" "$INSTDIR\bin\cclsh.exe" "" "$INSTDIR\bin\cclsh.exe"
 CreateShortcut "$SMPROGRAMS\CCLSH\Uninstall.lnk" "$INSTDIR\Uninstall.exe"
 WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "CCLSH ${CCLSH_VERSION}"
 WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${CCLSH_VERSION}"
 WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
 WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
 nsExec::ExecToLog '"$INSTDIR\bin\cclsh-user-path.exe" add "$INSTDIR\bin"'
 Pop $0
 StrCmp $0 0 path_done
 DetailPrint "Could not add CCLSH to PATH (status $0)."
 IfSilent path_done
 MessageBox MB_OK|MB_ICONEXCLAMATION "CCLSH was installed, but Setup could not add it to your PATH (status $0). Open CCLSH from the Start menu."
 path_done:
SectionEnd
Section "Uninstall"
 nsExec::ExecToLog '"$INSTDIR\bin\cclsh-user-path.exe" remove "$INSTDIR\bin"'
 Pop $0
 StrCmp $0 0 unpath_done
 DetailPrint "Could not remove $INSTDIR\bin from PATH (status $0)."
 IfSilent unpath_done
 MessageBox MB_OK|MB_ICONEXCLAMATION "Remove $INSTDIR\bin from your user PATH yourself (status $0)."
 unpath_done:
 Delete "$SMPROGRAMS\CCLSH\CCLSH.lnk"
 Delete "$SMPROGRAMS\CCLSH\Uninstall.lnk"
 RMDir "$SMPROGRAMS\CCLSH"
 DeleteRegKey HKCU "${UNINSTALL_KEY}"
 ; Installed files only; never the user's configuration or documents.
 RMDir /r "$INSTDIR\bin"
 RMDir /r "$INSTDIR\licenses"
 Delete "$INSTDIR\Uninstall.exe"
 RMDir "$INSTDIR"
SectionEnd
