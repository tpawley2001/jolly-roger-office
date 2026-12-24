; Jolly Roger Office: Windows installer (NSIS 3). Built on Linux by bundle/build-windows.sh.
; Per-user install (no admin): %LOCALAPPDATA%\Programs\Jolly Roger Office.
; /UPDATE (the launcher's "Update now"): waits for the launcher to close, shows only the progress
; page and starts the launcher again. /D=<folder> says which copy to replace.
; File types are added to "Open with" only; existing default apps (Word, Excel...) are left alone.

Unicode true
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "WordFunc.nsh"

!ifndef VERSION
  !define VERSION "0.1.0"
!endif
!ifndef STAGE
  !error "pass -DSTAGE=<staged dir>"
!endif
!ifndef OUTFILE
  !define OUTFILE "JollyRogerOffice-Setup-${VERSION}.exe"
!endif

!define NAME "Jolly Roger Office"
!define PUBLISHER "Hillyard Tech"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\JollyRogerOffice"
!define PROGID_PREFIX "JollyRogerOffice"

Name "${NAME}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\${NAME}"
InstallDirRegKey HKCU "Software\Hillyard Tech\${NAME}" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
AllowSkipFiles off  ; a program that can't be written stops the install; it is never left out
BrandingText "${NAME} ${VERSION}"

VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NAME}"
VIAddVersionKey "CompanyName" "${PUBLISHER}"
VIAddVersionKey "FileDescription" "${NAME} installer"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Hillyard Tech. Based on the ArtCraft Crafting Apps (MIT OR Apache-2.0)"

!define MUI_ICON "${STAGE}\icons\jolly-roger-office.ico"
!define MUI_UNICON "${STAGE}\icons\jolly-roger-office.ico"
!define MUI_WELCOMEPAGE_TITLE "Ahoy! Welcome aboard ${NAME}"
!define MUI_WELCOMEPAGE_TEXT "This installs ${NAME} ${VERSION}: Captain's Log (documents), Plunder Ledger (spreadsheets) and Broadside (presentations).$\r$\n$\r$\nIt installs for your account only and doesn't need administrator rights."
!define MUI_FINISHPAGE_RUN "$INSTDIR\jolly-roger-office.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${NAME}"

!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipInUpdate
!insertmacro MUI_PAGE_WELCOME
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipInUpdate
!insertmacro MUI_PAGE_LICENSE "${STAGE}\LICENSE.txt"
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipInUpdate
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipInUpdate
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Var Updating  ; 1 with /UPDATE
Var Unpacked  ; 1 while the new programs are unpacked and nothing has been replaced yet
!define WORK "$INSTDIR\.jolly-roger-update"  ; our own folder during an install, see PutInPlace

Function .onInit
  StrCpy $Updating 0
  ; One installer at a time. The handle is held until this process ends.
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "JollyRogerOfficeSetup") p .r0 ?e'
  Pop $1
  StrCmp $1 183 0 only_one  ; ERROR_ALREADY_EXISTS
  MessageBox MB_OK|MB_ICONINFORMATION "The ${NAME} installer is already running." /SD IDOK
  SetErrorLevel 3
  Quit
  only_one:
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/UPDATE" $1
  IfErrors not_updating
  StrCpy $Updating 1
  SetAutoClose true
  ; An update never goes back: something newer may have been installed since it was downloaded.
  ReadRegStr $0 HKCU "${UNINST_KEY}" "DisplayVersion"
  ${VersionCompare} "$0" "${VERSION}" $1
  StrCmp $1 1 0 not_newer
  MessageBox MB_OK|MB_ICONINFORMATION "${NAME} $0 is already installed, which is newer than this update." /SD IDOK
  SetErrorLevel 6
  Quit
  not_newer:
  ; The launcher that started this is closing: give it up to 20 seconds. If it is still open
  ; then (another window), the install step asks to close it.
  StrCpy $2 0
  wait_launcher:
  IfFileExists "$INSTDIR\jolly-roger-office.exe" 0 not_updating
  ClearErrors
  FileOpen $0 "$INSTDIR\jolly-roger-office.exe" a
  IfErrors 0 launcher_closed
  IntOp $2 $2 + 1
  IntCmp $2 80 not_updating
  Sleep 250
  Goto wait_launcher
  launcher_closed:
  FileClose $0
  not_updating:
  ClearErrors
FunctionEnd

Function SkipInUpdate
  StrCmp $Updating 1 0 +2
  Abort
FunctionEnd

Function .onInstSuccess
  IfSilent +3
  StrCmp $Updating 1 0 +2
  Exec '"$INSTDIR\jolly-roger-office.exe" --updated'
FunctionEnd

; After a failed or abandoned update, bring the start page back with a word about it.
Function .onInstFailed
  StrCmp $Unpacked 1 0 +2
  RMDir /r "${WORK}"
  IfSilent done
  StrCmp $Updating 1 0 done
  IfFileExists "$INSTDIR\jolly-roger-office.exe" 0 done
  Exec '"$INSTDIR\jolly-roger-office.exe" --update-failed'
  done:
FunctionEnd

; ProgID for one app: "Open with" entry, icon and open command.
!macro ProgId ID LABEL EXE ICO
  WriteRegStr HKCU "Software\Classes\${PROGID_PREFIX}.${ID}" "" "${LABEL}"
  WriteRegStr HKCU "Software\Classes\${PROGID_PREFIX}.${ID}\DefaultIcon" "" "$INSTDIR\icons\${ICO},0"
  WriteRegStr HKCU "Software\Classes\${PROGID_PREFIX}.${ID}\shell\open\command" "" '"$INSTDIR\${EXE}" "%1"'
  WriteRegStr HKCU "Software\Classes\Applications\${EXE}" "FriendlyAppName" "${LABEL}"
!macroend
!macro OpenWith EXT ID
  WriteRegStr HKCU "Software\Classes\.${EXT}\OpenWithProgids" "${PROGID_PREFIX}.${ID}" ""
!macroend
!macro UnOpenWith EXT ID
  DeleteRegValue HKCU "Software\Classes\.${EXT}\OpenWithProgids" "${PROGID_PREFIX}.${ID}"
!macroend

; Stop if a suite program is running: its .exe is locked, and a silent install would otherwise
; skip it without a word (a stale launcher was left behind that way). Closes nothing itself.
!macro EnsureClosed EXE LABEL
  !define _EC ${__LINE__}
  IfFileExists "$INSTDIR\${EXE}" 0 ec_done_${_EC}
  ec_retry_${_EC}:
  ClearErrors
  FileOpen $0 "$INSTDIR\${EXE}" a
  IfErrors 0 ec_ok_${_EC}
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "${LABEL} is open. Close it, then click Retry." /SD IDCANCEL IDRETRY ec_retry_${_EC}
  SetErrorLevel 3
  Abort "${LABEL} is open. Close it and run this again."
  ec_ok_${_EC}:
  FileClose $0
  ec_done_${_EC}:
  !undef _EC
!macroend
!macro EnsureAllClosed
  !insertmacro EnsureClosed "jolly-roger-office.exe" "Jolly Roger Office"
  !insertmacro EnsureClosed "apps\captains-log.exe" "Captain's Log"
  !insertmacro EnsureClosed "apps\plunder-ledger.exe" "Plunder Ledger"
  !insertmacro EnsureClosed "apps\broadside.exe" "Broadside"
!macroend

; The programs are unpacked in a folder of our own first. Then each old one gets a second name in
; old\ and the new one takes its place in a single step, so a program is never missing. Renaming
; old\ is the point of no return: until then a failure, or the next run after a crash, puts the old
; programs back. $3 becomes 1 when a step failed.
!define MOVE_REPLACE 9  ; MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH
!macro PutInPlace EXE
  !define _PP ${__LINE__}
  StrCmp $3 1 pp_done_${_PP}
  IfFileExists "$INSTDIR\${EXE}" 0 pp_new_${_PP}
  System::Call 'kernel32::CreateHardLinkW(w "${WORK}\old\${EXE}", w "$INSTDIR\${EXE}", p 0) i .r4'
  StrCmp $4 0 0 pp_new_${_PP}
  ; A disk without hard links: a real copy, whole before it counts as a backup.
  System::Call 'kernel32::CopyFileW(w "$INSTDIR\${EXE}", w "${WORK}\copying", i 0) i .r4'
  StrCmp $4 0 pp_failed_${_PP}
  System::Call 'kernel32::MoveFileExW(w "${WORK}\copying", w "${WORK}\old\${EXE}", i ${MOVE_REPLACE}) i .r4'
  StrCmp $4 0 pp_failed_${_PP}
  pp_new_${_PP}:
  System::Call 'kernel32::MoveFileExW(w "${WORK}\new\${EXE}", w "$INSTDIR\${EXE}", i ${MOVE_REPLACE}) i .r4'
  StrCmp $4 0 0 pp_done_${_PP}
  pp_failed_${_PP}:
  StrCpy $3 1
  pp_done_${_PP}:
  !undef _PP
!macroend
!macro TakeBack EXE
  !define _TB ${__LINE__}
  IfFileExists "${WORK}\old\${EXE}" 0 tb_done_${_TB}
  System::Call 'kernel32::MoveFileExW(w "${WORK}\old\${EXE}", w "$INSTDIR\${EXE}", i ${MOVE_REPLACE}) i .r4'
  StrCmp $4 0 0 tb_done_${_TB}
  StrCpy $5 1
  tb_done_${_TB}:
  !undef _TB
!macroend
; Undo what was replaced and drop our folder. Stops the install, keeping the backups, if it can't.
!macro TakeAllBack
  !define _TA ${__LINE__}
  StrCpy $5 0
  !insertmacro TakeBack "apps\captains-log.exe"
  !insertmacro TakeBack "apps\plunder-ledger.exe"
  !insertmacro TakeBack "apps\broadside.exe"
  !insertmacro TakeBack "jolly-roger-office.exe"
  StrCmp $5 0 ta_done_${_TA}
  SetErrorLevel 5
  Abort "Some of the old programs couldn't be put back. They are kept in ${WORK}\old; close the suite and run this again."
  ta_done_${_TA}:
  RMDir /r "${WORK}"
  !undef _TA
!macroend

Section "Install"
  !insertmacro EnsureAllClosed
  IfFileExists "${WORK}\*.*" 0 fresh
  IfFileExists "${WORK}\mark" ours
  RMDir "${WORK}"  ; only if it is empty
  IfFileExists "${WORK}\*.*" 0 fresh
  SetErrorLevel 4
  Abort "There is a folder ${WORK} that isn't the installer's. Move it away and run this again."
  ours:
  !insertmacro TakeAllBack
  fresh:
  ClearErrors
  CreateDirectory "${WORK}\old\apps"
  FileOpen $0 "${WORK}\mark" w
  FileClose $0
  SetOutPath "${WORK}\new"
  File "${STAGE}\jolly-roger-office.exe"
  SetOutPath "${WORK}\new\apps"
  File "${STAGE}\apps\captains-log.exe"
  File "${STAGE}\apps\plunder-ledger.exe"
  File "${STAGE}\apps\broadside.exe"
  SetOutPath "$INSTDIR"
  CreateDirectory "$INSTDIR\apps"
  IfErrors 0 unpacked
  RMDir /r "${WORK}"
  SetErrorLevel 4
  Abort "The new programs couldn't be unpacked. Is the disk full? What was installed before is unchanged."
  unpacked:
  StrCpy $Unpacked 1
  ; Someone may have opened a program while the files were unpacked.
  !insertmacro EnsureAllClosed
  StrCpy $Unpacked 0
  StrCpy $3 0
  !insertmacro PutInPlace "apps\captains-log.exe"
  !insertmacro PutInPlace "apps\plunder-ledger.exe"
  !insertmacro PutInPlace "apps\broadside.exe"
  !insertmacro PutInPlace "jolly-roger-office.exe"
  StrCmp $3 1 undo
  ClearErrors
  Rename "${WORK}\old" "${WORK}\replaced"
  IfErrors undo in_place
  undo:
  !insertmacro TakeAllBack
  SetErrorLevel 4
  Abort "A program couldn't be replaced. What was installed before is unchanged."
  in_place:
  RMDir /r "${WORK}"
  File "${STAGE}\README.txt"
  File "${STAGE}\LICENSE.txt"
  File /nonfatal "${STAGE}\*.dll"
  SetOutPath "$INSTDIR\apps"
  File /nonfatal "${STAGE}\apps\*.dll"
  SetOutPath "$INSTDIR\icons"
  File "${STAGE}\icons\*.ico"
  SetOutPath "$INSTDIR\licenses"
  File /r "${STAGE}\licenses\*"
  SetOutPath "$INSTDIR"

  !insertmacro ProgId "CaptainsLog" "Captain's Log" "apps\captains-log.exe" "captains-log.ico"
  !insertmacro ProgId "PlunderLedger" "Plunder Ledger" "apps\plunder-ledger.exe" "plunder-ledger.ico"
  !insertmacro ProgId "Broadside" "Broadside" "apps\broadside.exe" "broadside.ico"
  !insertmacro OpenWith "docx" "CaptainsLog"
  !insertmacro OpenWith "docm" "CaptainsLog"
  !insertmacro OpenWith "dotx" "CaptainsLog"
  !insertmacro OpenWith "doc" "CaptainsLog"
  !insertmacro OpenWith "odt" "CaptainsLog"
  !insertmacro OpenWith "rtf" "CaptainsLog"
  !insertmacro OpenWith "md" "CaptainsLog"
  !insertmacro OpenWith "xlsx" "PlunderLedger"
  !insertmacro OpenWith "xlsm" "PlunderLedger"
  !insertmacro OpenWith "xls" "PlunderLedger"
  !insertmacro OpenWith "ods" "PlunderLedger"
  !insertmacro OpenWith "csv" "PlunderLedger"
  !insertmacro OpenWith "pptx" "Broadside"
  !insertmacro OpenWith "pptm" "Broadside"
  !insertmacro OpenWith "ppsx" "Broadside"
  !insertmacro OpenWith "potx" "Broadside"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'  ; SHCNE_ASSOCCHANGED

  CreateDirectory "$SMPROGRAMS\${NAME}"
  CreateShortcut "$SMPROGRAMS\${NAME}\${NAME}.lnk" "$INSTDIR\jolly-roger-office.exe" "" "$INSTDIR\icons\jolly-roger-office.ico"
  CreateShortcut "$SMPROGRAMS\${NAME}\Captain's Log.lnk" "$INSTDIR\apps\captains-log.exe" "" "$INSTDIR\icons\captains-log.ico"
  CreateShortcut "$SMPROGRAMS\${NAME}\Plunder Ledger.lnk" "$INSTDIR\apps\plunder-ledger.exe" "" "$INSTDIR\icons\plunder-ledger.ico"
  CreateShortcut "$SMPROGRAMS\${NAME}\Broadside.lnk" "$INSTDIR\apps\broadside.exe" "" "$INSTDIR\icons\broadside.ico"
  CreateShortcut "$DESKTOP\${NAME}.lnk" "$INSTDIR\jolly-roger-office.exe" "" "$INSTDIR\icons\jolly-roger-office.ico"

  WriteUninstaller "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "Software\Hillyard Tech\${NAME}" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "${PUBLISHER}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\icons\jolly-roger-office.ico"
  WriteRegStr HKCU "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINST_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${UNINST_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "Uninstall"
  !insertmacro EnsureAllClosed
  !insertmacro UnOpenWith "docx" "CaptainsLog"
  !insertmacro UnOpenWith "docm" "CaptainsLog"
  !insertmacro UnOpenWith "dotx" "CaptainsLog"
  !insertmacro UnOpenWith "doc" "CaptainsLog"
  !insertmacro UnOpenWith "odt" "CaptainsLog"
  !insertmacro UnOpenWith "rtf" "CaptainsLog"
  !insertmacro UnOpenWith "md" "CaptainsLog"
  !insertmacro UnOpenWith "xlsx" "PlunderLedger"
  !insertmacro UnOpenWith "xlsm" "PlunderLedger"
  !insertmacro UnOpenWith "xls" "PlunderLedger"
  !insertmacro UnOpenWith "ods" "PlunderLedger"
  !insertmacro UnOpenWith "csv" "PlunderLedger"
  !insertmacro UnOpenWith "pptx" "Broadside"
  !insertmacro UnOpenWith "pptm" "Broadside"
  !insertmacro UnOpenWith "ppsx" "Broadside"
  !insertmacro UnOpenWith "potx" "Broadside"
  DeleteRegKey HKCU "Software\Classes\${PROGID_PREFIX}.CaptainsLog"
  DeleteRegKey HKCU "Software\Classes\${PROGID_PREFIX}.PlunderLedger"
  DeleteRegKey HKCU "Software\Classes\${PROGID_PREFIX}.Broadside"
  DeleteRegKey HKCU "Software\Classes\Applications\captains-log.exe"
  DeleteRegKey HKCU "Software\Classes\Applications\plunder-ledger.exe"
  DeleteRegKey HKCU "Software\Classes\Applications\broadside.exe"
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'

  Delete "$DESKTOP\${NAME}.lnk"
  RMDir /r "$SMPROGRAMS\${NAME}"
  ; Only what we installed; user settings in %APPDATA% are kept.
  RMDir /r "$INSTDIR\apps"
  IfFileExists "${WORK}\mark" 0 +2
  RMDir /r "${WORK}"
  RMDir /r "$INSTDIR\icons"
  RMDir /r "$INSTDIR\licenses"
  Delete "$INSTDIR\jolly-roger-office.exe"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\README.txt"
  Delete "$INSTDIR\LICENSE.txt"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNINST_KEY}"
  DeleteRegKey HKCU "Software\Hillyard Tech\${NAME}"
  DeleteRegKey /ifempty HKCU "Software\Hillyard Tech"
SectionEnd
