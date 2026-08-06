; Amber for foobar2000 — NSIS Installer
; ============================================================================
; Installs the Amber panel scripts + layout into an existing foobar2000 v2 x64
; profile. It refuses to run if:
;   - foobar2000 cannot be located
;   - foobar2000 is older than v2.0
;   - JSplitter is not installed for x64 (Amber cannot function without it)
;
; It does NOT install foobar2000 itself, and does NOT bundle third-party
; components whose redistribution terms are unverified (JSplitter, ESLyric,
; Spectrum Analyzer, Waveform Minibar). If optional components are missing,
; the installer reports it and links to their official sources.
;
; SAFETY: backs up the existing layout before modifying anything. The installer
; never replaces theme.fth — the user imports the layout manually. See the
; "Layout policy" note in the install section.
;
; BUILD: run `python3 scripts/stage-release.py` first. It populates
; dist/staging/ (the payload) and generates dist/staging/version.nsh (the
; version + URL defines below). Then:
;     makensis installer/Amber.nsi

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "nsDialogs.nsh"
!include "WinVer.nsh"

; ============================================================================
; Configuration
; ============================================================================
; Generated from manifest.json by scripts/stage-release.py — the single source
; of truth for version and component URLs. Never hardcode the version here.
; It lives outside staging/ so it stays out of the user-facing theme zip.
!include "..\dist\version.nsh"

; Installer metadata
Name "${PRODUCT_NAME} ${PRODUCT_VERSION}"
OutFile "..\dist\Amber-Setup-x64-${PRODUCT_VERSION}.exe"
SetCompressor /SOLID lzma
Unicode true

; Amber only ever writes inside the foobar2000 profile directory (%APPDATA% or
; a portable folder), so elevation is never required. If the profile turns out
; to be unwritable we tell the user rather than silently failing.
RequestExecutionLevel user

; $INSTDIR is the directory the uninstaller lives in: <profile>\amber
InstallDir "$APPDATA\foobar2000-v2\amber"

VIProductVersion "${PRODUCT_VERSION_QUAD}"
VIAddVersionKey "ProductName" "${PRODUCT_NAME}"
VIAddVersionKey "ProductVersion" "${PRODUCT_VERSION}"
VIAddVersionKey "FileVersion" "${PRODUCT_VERSION}"
VIAddVersionKey "CompanyName" "${PRODUCT_PUBLISHER}"
VIAddVersionKey "LegalCopyright" "${PRODUCT_PUBLISHER}"
VIAddVersionKey "FileDescription" "${PRODUCT_NAME} installer"

; ============================================================================
; UI
; ============================================================================
!define MUI_ICON "assets\amber.ico"
!define MUI_UNICON "assets\amber.ico"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_BITMAP "assets\header.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP "assets\welcome.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "assets\welcome.bmp"
!define MUI_ABORTWARNING

; ============================================================================
; Variables
; ============================================================================
Var FB2K_PATH          ; foobar2000 root (e.g., C:\Program Files\foobar2000)
Var PROFILE_DIR        ; profile root (portable or roaming)
Var IS_PORTABLE        ; 1 if portable_mode_enabled is present
Var JSPLITTER_OK       ; 1 if JSplitter x64 is present
Var FB2K_ARCH          ; "x64", "x86" or "" if undetermined
Var FB2K_VERSION       ; major.minor read from foobar2000.exe
Var BACKUP_TIMESTAMP   ; e.g., 20260806-153000
Var BACKUP_DIR         ; full path to this run's backup folder ("" if none)
Var EXISTING_LAYOUT    ; 1 if theme.fth existed before install

; Detect page controls
Var Dlg
Var PathText
Var StatusLabel

; Component page controls
Var OptMissing         ; space-separated ids of missing optional components

; ============================================================================
; Pages
; ============================================================================
!insertmacro MUI_PAGE_WELCOME
Page custom DetectPageCreate DetectPageLeave
Page custom ComponentPageCreate ComponentPageLeave
!insertmacro MUI_PAGE_INSTFILES

!define MUI_FINISHPAGE_TITLE "Amber is installed"
!define MUI_FINISHPAGE_TEXT "Amber's scripts and layout are in place.$\r$\n$\r$\nTo apply the theme:$\r$\n    1.  Open foobar2000$\r$\n    2.  Preferences -> Display -> Default User Interface$\r$\n    3.  Import theme, and choose:$\r$\n         $PROFILE_DIR\amber-layouts\amber-standard.fth$\r$\n$\r$\nYour previous layout was backed up and is safe to restore at any time."
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Open the folder containing the Amber layout"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION OpenLayoutsFolder
!define MUI_FINISHPAGE_LINK "Amber on GitHub"
!define MUI_FINISHPAGE_LINK_LOCATION "${PRODUCT_WEB_SITE}"
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

; ============================================================================
; Detection helpers
; ============================================================================

; Accepts a candidate directory in $R0. If it holds foobar2000.exe and we have
; not settled on a path yet, adopt it. Used to walk the registry/path probes in
; priority order without repeating the existence check at every call site.
Function TryCandidate
  ${If} $FB2K_PATH != ""
    Return
  ${EndIf}
  ${If} $R0 == ""
    Return
  ${EndIf}
  IfFileExists "$R0\foobar2000.exe" 0 +2
    StrCpy $FB2K_PATH "$R0"
FunctionEnd

; Populates $FB2K_PATH by probing, in order: the registry keys foobar2000
; writes on install, the App Paths entry, then the conventional locations.
Function DetectFb2k
  StrCpy $FB2K_PATH ""

  ReadRegStr $R0 HKLM "SOFTWARE\foobar2000" "InstallDir"
  Call TryCandidate
  ReadRegStr $R0 HKCU "SOFTWARE\foobar2000" "InstallDir"
  Call TryCandidate

  ReadRegStr $R0 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\foobar2000" "InstallLocation"
  Call TryCandidate
  ReadRegStr $R0 HKCU "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\foobar2000" "InstallLocation"
  Call TryCandidate

  ; App Paths stores the full path to the executable, so step up one level.
  ReadRegStr $R1 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\foobar2000.exe" ""
  ${If} $R1 != ""
    ${GetParent} "$R1" $R0
    Call TryCandidate
  ${EndIf}

  StrCpy $R0 "$PROGRAMFILES64\foobar2000"
  Call TryCandidate
  StrCpy $R0 "$PROGRAMFILES\foobar2000"
  Call TryCandidate
  StrCpy $R0 "C:\foobar2000"
  Call TryCandidate
FunctionEnd

; Reads the version resource of foobar2000.exe into $FB2K_VERSION ("2.24"),
; and leaves the major version in $R2 for the caller's comparison.
Function ReadFb2kVersion
  StrCpy $FB2K_VERSION ""
  StrCpy $R2 0
  IfFileExists "$FB2K_PATH\foobar2000.exe" 0 done
    ClearErrors
    GetDLLVersion "$FB2K_PATH\foobar2000.exe" $R0 $R1
    ${If} ${Errors}
      Goto done
    ${EndIf}
    IntOp $R2 $R0 >> 16
    IntOp $R2 $R2 & 0xFFFF          ; major
    IntOp $R3 $R0 & 0xFFFF          ; minor
    StrCpy $FB2K_VERSION "$R2.$R3"
  done:
FunctionEnd

; Resolves $PROFILE_DIR and $IS_PORTABLE.
;
; foobar2000 keeps its profile next to the executable when portable_mode_enabled
; is present, otherwise under %APPDATA%. v2 uses the "foobar2000-v2" folder, but
; a profile carried over from v1 can still be named "foobar2000" — prefer the v2
; folder and fall back only when the v1 one looks like a real x64 v2 profile.
Function ResolveProfile
  StrCpy $IS_PORTABLE "0"
  StrCpy $PROFILE_DIR ""

  IfFileExists "$FB2K_PATH\portable_mode_enabled" 0 roaming
    StrCpy $IS_PORTABLE "1"
    StrCpy $PROFILE_DIR "$FB2K_PATH\profile"
    Return

  roaming:
    IfFileExists "$APPDATA\foobar2000-v2\*.*" 0 +3
      StrCpy $PROFILE_DIR "$APPDATA\foobar2000-v2"
      Return

    IfFileExists "$APPDATA\foobar2000\user-components-x64\*.*" 0 +3
      StrCpy $PROFILE_DIR "$APPDATA\foobar2000"
      Return

    ; Nothing exists yet — foobar2000 v2 has never been run. Point at the
    ; canonical v2 location; the install section creates it.
    StrCpy $PROFILE_DIR "$APPDATA\foobar2000-v2"
FunctionEnd

; Determines architecture and JSplitter availability in one pass.
;
; JSplitter living in user-components-x64 is proof of an x64 v2 profile, which
; is exactly what Amber needs — so a single probe answers both questions. A hit
; in the 32-bit user-components folder means the user is running x86 and needs
; to be told so explicitly rather than seeing a vague "component missing".
Function DetectComponents
  StrCpy $JSPLITTER_OK "0"
  StrCpy $FB2K_ARCH ""

  IfFileExists "$PROFILE_DIR\user-components-x64\foo_uie_jsplitter\*.*" 0 +4
    StrCpy $JSPLITTER_OK "1"
    StrCpy $FB2K_ARCH "x64"
    Return

  IfFileExists "$PROFILE_DIR\user-components-x64\*.*" 0 +2
    StrCpy $FB2K_ARCH "x64"

  IfFileExists "$PROFILE_DIR\user-components\foo_uie_jsplitter\*.*" 0 +2
    StrCpy $FB2K_ARCH "x86"
FunctionEnd

; Appends $R9 to $OptMissing when the named component folder is absent.
!macro CHECK_OPTIONAL id
  IfFileExists "$PROFILE_DIR\user-components-x64\${id}\*.*" +2 0
    StrCpy $OptMissing "$OptMissing ${id}"
!macroend

; ============================================================================
; Custom Page: locate foobar2000
; ============================================================================
Function DetectPageCreate
  !insertmacro MUI_HEADER_TEXT "Locate foobar2000" \
    "Amber installs into your foobar2000 v2 (x64) profile."

  Call DetectFb2k
  ${If} $FB2K_PATH != ""
    Call ResolveProfile
  ${EndIf}

  nsDialogs::Create 1018
  Pop $Dlg
  ${If} $Dlg == error
    Abort
  ${EndIf}

  ${NSD_CreateLabel} 0 0 100% 24u \
    "Select the folder where foobar2000 is installed. Amber writes only into \
that installation's profile folder — the player itself is left untouched."
  Pop $R0

  ${NSD_CreateText} 0 30u 78% 13u "$FB2K_PATH"
  Pop $PathText

  ${NSD_CreateButton} 80% 29u 20% 15u "Browse..."
  Pop $R0
  ${NSD_OnClick} $R0 OnBrowse

  ${NSD_CreateLabel} 0 52u 100% 60u ""
  Pop $StatusLabel

  Call RefreshStatus
  nsDialogs::Show
FunctionEnd

Function OnBrowse
  nsDialogs::SelectFolderDialog "Select your foobar2000 folder" "$FB2K_PATH"
  Pop $R0
  ${If} $R0 != error
    StrCpy $FB2K_PATH "$R0"
    ${NSD_SetText} $PathText "$FB2K_PATH"
    Call ResolveProfile
    Call RefreshStatus
  ${EndIf}
FunctionEnd

; Re-runs validation and rewrites the status block. Called on page creation and
; after every browse, so the message always describes the current selection.
Function RefreshStatus
  ${If} $FB2K_PATH == ""
    SetCtlColors $StatusLabel 0xB00020 transparent
    ${NSD_SetText} $StatusLabel "foobar2000 was not found automatically.$\r$\nUse Browse to select the folder containing foobar2000.exe."
    Return
  ${EndIf}

  IfFileExists "$FB2K_PATH\foobar2000.exe" 0 not_fb2k

  Call ReadFb2kVersion
  Call ResolveProfile
  Call DetectComponents

  ${If} $R2 < 2
  ${AndIf} $FB2K_VERSION != ""
    SetCtlColors $StatusLabel 0xB00020 transparent
    ${NSD_SetText} $StatusLabel "Found foobar2000 $FB2K_VERSION.$\r$\nAmber requires version ${FB2K_MIN_VERSION} or newer."
    Return
  ${EndIf}

  ${If} $FB2K_ARCH == "x86"
    SetCtlColors $StatusLabel 0xB00020 transparent
    ${NSD_SetText} $StatusLabel "This looks like a 32-bit (x86) foobar2000 profile.$\r$\nAmber requires the 64-bit build of foobar2000 v2."
    Return
  ${EndIf}

  StrCpy $R1 ""
  ${If} $IS_PORTABLE == "1"
    StrCpy $R1 "portable"
  ${Else}
    StrCpy $R1 "standard"
  ${EndIf}

  SetCtlColors $StatusLabel 0x1F6F3C transparent
  ${NSD_SetText} $StatusLabel "foobar2000 $FB2K_VERSION detected ($R1 installation).$\r$\n$\r$\nProfile folder:$\r$\n$PROFILE_DIR"
  Return

  not_fb2k:
    SetCtlColors $StatusLabel 0xB00020 transparent
    ${NSD_SetText} $StatusLabel "foobar2000.exe was not found in:$\r$\n$FB2K_PATH"
FunctionEnd

Function DetectPageLeave
  ${NSD_GetText} $PathText $FB2K_PATH

  ${If} $FB2K_PATH == ""
    MessageBox MB_ICONEXCLAMATION "Please select your foobar2000 folder."
    Abort
  ${EndIf}

  IfFileExists "$FB2K_PATH\foobar2000.exe" 0 bad_path

  Call ReadFb2kVersion
  ${If} $FB2K_VERSION != ""
  ${AndIf} $R2 < 2
    MessageBox MB_ICONSTOP "Amber requires foobar2000 ${FB2K_MIN_VERSION} or newer.$\r$\nThe selected installation reports version $FB2K_VERSION."
    Abort
  ${EndIf}

  Call ResolveProfile
  Call DetectComponents

  ${If} $FB2K_ARCH == "x86"
    MessageBox MB_ICONSTOP "Amber requires the 64-bit build of foobar2000 v2.$\r$\nThe selected profile contains 32-bit components."
    Abort
  ${EndIf}

  StrCpy $INSTDIR "$PROFILE_DIR\amber"
  Return

  bad_path:
    MessageBox MB_ICONSTOP "foobar2000.exe was not found in:$\r$\n$FB2K_PATH"
    Abort
FunctionEnd

; ============================================================================
; Custom Page: component status
; ============================================================================
Function ComponentPageCreate
  !insertmacro MUI_HEADER_TEXT "Components" \
    "Amber runs on JSplitter. Optional components add extra panels."

  Call DetectComponents
  StrCpy $OptMissing ""
  !insertmacro CHECK_OPTIONAL "foo_uie_eslyric"
  !insertmacro CHECK_OPTIONAL "foo_vis_spectrum_analyzer"
  !insertmacro CHECK_OPTIONAL "foo_wave_minibar_mod"

  nsDialogs::Create 1018
  Pop $Dlg
  ${If} $Dlg == error
    Abort
  ${EndIf}

  ${If} $JSPLITTER_OK == "1"
    ${NSD_CreateLabel} 0 0 100% 12u "Required:  JSplitter — installed"
    Pop $R0
    SetCtlColors $R0 0x1F6F3C transparent
  ${Else}
    ${NSD_CreateLabel} 0 0 100% 24u \
      "Required:  JSplitter — NOT INSTALLED$\r$\nAmber cannot load a single panel without it. Install JSplitter, then run this installer again."
    Pop $R0
    SetCtlColors $R0 0xB00020 transparent

    ${NSD_CreateLink} 0 26u 100% 12u "Download JSplitter"
    Pop $R0
    ${NSD_OnClick} $R0 OnJSplitterLink
  ${EndIf}

  ${If} $OptMissing == ""
    ${NSD_CreateLabel} 0 48u 100% 24u \
      "Optional:  ESLyric, Spectrum Analyzer and Waveform Minibar are all installed. The default layout will use every panel."
    Pop $R0
    SetCtlColors $R0 0x1F6F3C transparent
  ${Else}
    ${NSD_CreateLabel} 0 48u 100% 46u \
      "Optional components missing:$\r$\n   $OptMissing$\r$\n$\r$\nAmber installs fine without them — the panels that need them show an install hint instead, and playback is unaffected."
    Pop $R0

    ${NSD_CreateLink} 0 96u 100% 12u "Where to get the optional components"
    Pop $R0
    ${NSD_OnClick} $R0 OnOptionalLink
  ${EndIf}

  nsDialogs::Show
FunctionEnd

Function OnJSplitterLink
  ExecShell "open" "${JSPLITTER_URL}"
FunctionEnd

Function OnOptionalLink
  ExecShell "open" "${PRODUCT_WEB_SITE}/blob/main/INSTALL.md"
FunctionEnd

Function ComponentPageLeave
  ${If} $JSPLITTER_OK == "0"
    MessageBox MB_ICONSTOP "JSplitter is required.$\r$\nInstall it in foobar2000 first, then run this installer again."
    Abort
  ${EndIf}
FunctionEnd

; ============================================================================
; Install
; ============================================================================
Section "Install" SEC01
  ${If} $JSPLITTER_OK == "0"
    MessageBox MB_ICONSTOP "Amber requires JSplitter to function.$\r$\nPlease install JSplitter first, then run this installer again."
    Abort
  ${EndIf}

  ; --- 0. Make sure we can actually write to the profile --------------------
  CreateDirectory "$PROFILE_DIR"
  ClearErrors
  FileOpen $0 "$PROFILE_DIR\.amber-write-test" w
  ${If} ${Errors}
    MessageBox MB_ICONSTOP "The profile folder is not writable:$\r$\n$PROFILE_DIR$\r$\n$\r$\nIf foobar2000 is installed in Program Files in portable mode, re-run this installer as Administrator."
    Abort
  ${EndIf}
  FileClose $0
  Delete "$PROFILE_DIR\.amber-write-test"

  ; --- 1. Back up the existing layout --------------------------------------
  DetailPrint "Backing up existing layout..."
  ${GetTime} "" "L" $0 $1 $2 $3 $4 $5 $6
  StrCpy $BACKUP_TIMESTAMP "$2$1$0-$4$5$6"
  StrCpy $BACKUP_DIR ""
  StrCpy $EXISTING_LAYOUT "0"

  IfFileExists "$PROFILE_DIR\theme.fth" 0 no_layout
    StrCpy $EXISTING_LAYOUT "1"
    StrCpy $BACKUP_DIR "$PROFILE_DIR\amber-backups\$BACKUP_TIMESTAMP"
    CreateDirectory "$BACKUP_DIR"
    CopyFiles /SILENT "$PROFILE_DIR\theme.fth" "$BACKUP_DIR\theme.fth"
    DetailPrint "Previous layout backed up to $BACKUP_DIR"
  no_layout:

  ; A previous Amber install leaves scripts behind; back those up too so a
  ; user who edited the tunables at the top of a panel can get them back.
  IfFileExists "$PROFILE_DIR\amber\*.js" 0 no_scripts
    ${If} $BACKUP_DIR == ""
      StrCpy $BACKUP_DIR "$PROFILE_DIR\amber-backups\$BACKUP_TIMESTAMP"
      CreateDirectory "$BACKUP_DIR"
    ${EndIf}
    CreateDirectory "$BACKUP_DIR\amber"
    CopyFiles /SILENT "$PROFILE_DIR\amber\*.js" "$BACKUP_DIR\amber"
    DetailPrint "Previous Amber scripts backed up to $BACKUP_DIR\amber"
  no_scripts:

  ; --- 2. Panel scripts -----------------------------------------------------
  DetailPrint "Installing Amber panels..."
  SetOutPath "$PROFILE_DIR\amber"
  File "..\dist\staging\amber\amber-lib.js"
  File "..\dist\staging\amber\coverflow.js"
  File "..\dist\staging\amber\albumcard.js"
  File "..\dist\staging\amber\playlists.js"
  File "..\dist\staging\amber\controls.js"
  File "..\dist\staging\amber\README.md"

  ; --- 3. Layouts -----------------------------------------------------------
  SetOutPath "$PROFILE_DIR\amber-layouts"
  File "..\dist\staging\amber-layouts\amber-standard.fth"

  ; --- 4. Docs --------------------------------------------------------------
  SetOutPath "$PROFILE_DIR\amber"
  File "..\dist\staging\README.md"
  File "..\dist\staging\INSTALL.md"
  File "..\dist\staging\CHANGELOG.md"
  File "..\dist\staging\LICENSE"
  File "..\dist\staging\manifest.json"
  IfFileExists "..\dist\staging\THIRD_PARTY_LICENSES.md" 0 +2
    File "..\dist\staging\THIRD_PARTY_LICENSES.md"

  ; --- 5. Layout policy -----------------------------------------------------
  ; The installer deliberately does NOT overwrite theme.fth. Importing the
  ; layout is a one-click action inside foobar2000, whereas a bad automatic
  ; overwrite costs the user a layout they may have spent hours on. The finish
  ; page tells them exactly which file to import.
  ;
  ; An opt-in "apply Amber now" checkbox is the natural next step once the
  ; backup path above has seen real-world use.

  ; --- 6. Uninstaller -------------------------------------------------------
  SetOutPath "$PROFILE_DIR\amber"
  WriteUninstaller "$PROFILE_DIR\amber\Uninstall-Amber.exe"

  FileOpen $0 "$PROFILE_DIR\amber\.install-meta.txt" w
  FileWrite $0 "PROFILE_DIR=$PROFILE_DIR$\r$\n"
  FileWrite $0 "BACKUP_TIMESTAMP=$BACKUP_TIMESTAMP$\r$\n"
  FileWrite $0 "EXISTING_LAYOUT=$EXISTING_LAYOUT$\r$\n"
  FileWrite $0 "VERSION=${PRODUCT_VERSION}$\r$\n"
  FileClose $0

  ; Register in Programs and Features, scoped to the current user because the
  ; installer never elevates.
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "DisplayName" "${PRODUCT_NAME}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "DisplayVersion" "${PRODUCT_VERSION}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "Publisher" "${PRODUCT_PUBLISHER}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "URLInfoAbout" "${PRODUCT_WEB_SITE}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "InstallLocation" "$PROFILE_DIR\amber"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "UninstallString" "$\"$PROFILE_DIR\amber\Uninstall-Amber.exe$\""
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber" \
    "NoRepair" 1

  DetailPrint "Amber ${PRODUCT_VERSION} installed to $PROFILE_DIR"
SectionEnd

Function OpenLayoutsFolder
  ExecShell "open" "$PROFILE_DIR\amber-layouts"
FunctionEnd

; ============================================================================
; Uninstaller
; ============================================================================

; Reads "KEY=VALUE" from $R0 into $R1, trimming the trailing CRLF that FileRead
; keeps. Returns "" when the line does not carry the expected key.
!macro READ_META_VALUE key
  Push $R2
  StrLen $R2 "${key}="
  StrCpy $R3 $R0 $R2
  ${If} $R3 == "${key}="
    StrCpy $R1 $R0 "" $R2
    ; strip trailing CR/LF
    ${Do}
      StrCpy $R2 $R1 "" -1
      ${If} $R2 == "$\r"
      ${OrIf} $R2 == "$\n"
        StrCpy $R1 $R1 -1
      ${Else}
        ${ExitDo}
      ${EndIf}
    ${Loop}
  ${Else}
    StrCpy $R1 ""
  ${EndIf}
  Pop $R2
!macroend

Function un.onInit
  StrCpy $PROFILE_DIR ""
FunctionEnd

Section "Uninstall"
  ; $INSTDIR is <profile>\amber. Read the recorded profile path rather than
  ; inferring it, so a relocated profile still uninstalls cleanly.
  IfFileExists "$INSTDIR\.install-meta.txt" 0 meta_missing
    ClearErrors
    FileOpen $9 "$INSTDIR\.install-meta.txt" r
    ${If} ${Errors}
      Goto meta_missing
    ${EndIf}
    ${Do}
      ClearErrors
      FileRead $9 $R0
      ${If} ${Errors}
        ${ExitDo}
      ${EndIf}
      !insertmacro READ_META_VALUE "PROFILE_DIR"
      ${If} $R1 != ""
        StrCpy $PROFILE_DIR $R1
      ${EndIf}
    ${Loop}
    FileClose $9

  meta_missing:
  ${If} $PROFILE_DIR == ""
    ${GetParent} "$INSTDIR" $PROFILE_DIR
  ${EndIf}

  ; --- 1. Remove Amber's own files -----------------------------------------
  ; Scoped to the two directories Amber owns. amber-backups is deliberately
  ; left in place — it holds the user's pre-Amber layout.
  Delete "$PROFILE_DIR\amber\*.js"
  Delete "$PROFILE_DIR\amber\README.md"
  Delete "$PROFILE_DIR\amber\INSTALL.md"
  Delete "$PROFILE_DIR\amber\CHANGELOG.md"
  Delete "$PROFILE_DIR\amber\LICENSE"
  Delete "$PROFILE_DIR\amber\manifest.json"
  Delete "$PROFILE_DIR\amber\THIRD_PARTY_LICENSES.md"
  Delete "$PROFILE_DIR\amber\.install-meta.txt"
  RMDir /r "$PROFILE_DIR\amber-layouts"

  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Amber"

  ; --- 2. Layout policy -----------------------------------------------------
  ; theme.fth is left exactly as-is. The user may have kept editing it after
  ; installing Amber, so silently reverting it would destroy their work. The
  ; message below tells them where the backup is if they want it back.

  ; --- 3. Remove the uninstaller itself ------------------------------------
  Delete "$PROFILE_DIR\amber\Uninstall-Amber.exe"
  RMDir "$PROFILE_DIR\amber"

  IfFileExists "$PROFILE_DIR\amber-backups\*.*" 0 +3
    MessageBox MB_OK "Amber has been uninstalled.$\r$\n$\r$\nYour previous layout is still backed up at:$\r$\n$PROFILE_DIR\amber-backups$\r$\n$\r$\nTo restore it, import that theme.fth from Preferences -> Display -> Default User Interface."
    Goto done
  MessageBox MB_OK "Amber has been uninstalled."
  done:
SectionEnd
