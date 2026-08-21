Unicode true
ManifestDPIAware true
; Add in `dpiAwareness` `PerMonitorV2` to manifest for Windows 10 1607+ (note this should not affect lower versions since they should be able to ignore this and pick up `dpiAware` `true` set by `ManifestDPIAware true`)
; Currently undocumented on NSIS's website but is in the Docs folder of source tree, see
; https://github.com/kichik/nsis/blob/5fc0b87b819a9eec006df4967d08e522ddd651c9/Docs/src/attributes.but#L286-L300
; https://github.com/tauri-apps/tauri/pull/10106
ManifestDPIAwareness PerMonitorV2

!if "bzip2" == "none"
  SetCompress off
!else
  ; Set the compression algorithm. We default to LZMA.
  SetCompressor /SOLID "bzip2"
!endif

; Keep above !include to stay ahead of any plugin command
; see https://github.com/tauri-apps/tauri/pull/15422#discussion_r3289239624

!include MUI2.nsh
!include FileFunc.nsh
!include x64.nsh
!include WordFunc.nsh
!include "utils.nsh"
!include "FileAssociation.nsh"
!include "Win\COM.nsh"
!include "Win\Propkey.nsh"
!include "StrFunc.nsh"
${StrCase}
${StrLoc}


!define WEBVIEW2APPGUID "{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}"

!define MANUFACTURER "ooo"
!define PRODUCTNAME "OOOSplat"
!define VERSION "0.3.0"
!define VERSIONWITHBUILD "0.3.0.0"
!define HOMEPAGE "https://github.com/ooolabdev/ooosplat"
!define INSTALLMODE "perMachine"
!define LICENSE "A:\project\splat\src-tauri\target\release\nsis\x64\license_file"
!define INSTALLERICON ""
!define SIDEBARIMAGE ""
!define HEADERIMAGE ""
!define UNINSTALLERICON ""
!define UNINSTALLERHEADERIMAGE ""
!define MAINBINARYNAME "splat-app"
!define MAINBINARYSRCPATH "A:\project\splat\src-tauri\target\release\splat-app.exe"
!define BUNDLEID "studio.ooo.splat"
!define COPYRIGHT ""
!define OUTFILE "nsis-output.exe"
!define ARCH "x64"
!define ADDITIONALPLUGINSPATH "C:\Users\YanMJ\AppData\Local\tauri\NSIS\Plugins\x86-unicode\additional"
!define ALLOWDOWNGRADES "true"
!define DISPLAYLANGUAGESELECTOR "false"
!define INSTALLWEBVIEW2MODE "downloadBootstrapper"
!define WEBVIEW2INSTALLERARGS "/silent"
!define WEBVIEW2BOOTSTRAPPERPATH ""
!define WEBVIEW2INSTALLERPATH ""
!define MINIMUMWEBVIEW2VERSION ""
!define UNINSTKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCTNAME}"
!define MANUKEY "Software\${MANUFACTURER}"
!define MANUPRODUCTKEY "${MANUKEY}\${PRODUCTNAME}"
!define UNINSTALLERSIGNCOMMAND ""
!define ESTIMATEDSIZE "1363769"
!define STARTMENUFOLDER ""

Var PassiveMode
Var UpdateMode
Var NoShortcutMode
Var WixMode
Var OldMainBinaryName

Name "${PRODUCTNAME}"
BrandingText "${COPYRIGHT}"
OutFile "${OUTFILE}"

; We don't actually use this value as default install path,
; it's just for nsis to append the product name folder in the directory selector
; https://nsis.sourceforge.io/Reference/InstallDir
!define PLACEHOLDER_INSTALL_DIR "placeholder\${PRODUCTNAME}"
InstallDir "${PLACEHOLDER_INSTALL_DIR}"

VIProductVersion "${VERSIONWITHBUILD}"
VIAddVersionKey "ProductName" "${PRODUCTNAME}"
VIAddVersionKey "FileDescription" "${PRODUCTNAME}"
VIAddVersionKey "LegalCopyright" "${COPYRIGHT}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"

# additional plugins
!addplugindir "${ADDITIONALPLUGINSPATH}"

; Uninstaller signing command
!if "${UNINSTALLERSIGNCOMMAND}" != ""
  !uninstfinalize '${UNINSTALLERSIGNCOMMAND}'
!endif

; Handle install mode, `perUser`, `perMachine` or `both`
!if "${INSTALLMODE}" == "perMachine"
  RequestExecutionLevel admin
!endif

!if "${INSTALLMODE}" == "currentUser"
  RequestExecutionLevel user
!endif

!if "${INSTALLMODE}" == "both"
  !define MULTIUSER_MUI
  !define MULTIUSER_INSTALLMODE_INSTDIR "${PRODUCTNAME}"
  !define MULTIUSER_INSTALLMODE_COMMANDLINE
  !if "${ARCH}" == "x64"
    !define MULTIUSER_USE_PROGRAMFILES64
  !else if "${ARCH}" == "arm64"
    !define MULTIUSER_USE_PROGRAMFILES64
  !endif
  !define MULTIUSER_INSTALLMODE_DEFAULT_REGISTRY_KEY "${UNINSTKEY}"
  !define MULTIUSER_INSTALLMODE_DEFAULT_REGISTRY_VALUENAME "CurrentUser"
  !define MULTIUSER_INSTALLMODEPAGE_SHOWUSERNAME
  !define MULTIUSER_INSTALLMODE_FUNCTION RestorePreviousInstallLocation
  !define MULTIUSER_EXECUTIONLEVEL Highest
  !include MultiUser.nsh
!endif

; Installer icon
!if "${INSTALLERICON}" != ""
  !define MUI_ICON "${INSTALLERICON}"
!endif

; Installer sidebar image
!if "${SIDEBARIMAGE}" != ""
  !define MUI_WELCOMEFINISHPAGE_BITMAP "${SIDEBARIMAGE}"
!endif

; Enable header images for installer and uninstaller pages when either image is configured.
!if "${HEADERIMAGE}" != ""
  !define MUI_HEADERIMAGE
!else if "${UNINSTALLERHEADERIMAGE}" != ""
  !define MUI_HEADERIMAGE
!endif

; Installer header image
!if "${HEADERIMAGE}" != ""
  !define MUI_HEADERIMAGE_BITMAP "${HEADERIMAGE}"
!endif

; Uninstaller header image
!if "${UNINSTALLERHEADERIMAGE}" != ""
  !define MUI_HEADERIMAGE_UNBITMAP "${UNINSTALLERHEADERIMAGE}"
!endif

; Uninstaller icon
!if "${UNINSTALLERICON}" != ""
  !define MUI_UNICON "${UNINSTALLERICON}"
!endif

; Define registry key to store installer language
!define MUI_LANGDLL_REGISTRY_ROOT "HKCU"
!define MUI_LANGDLL_REGISTRY_KEY "${MANUPRODUCTKEY}"
!define MUI_LANGDLL_REGISTRY_VALUENAME "Installer Language"

; Installer pages, must be ordered as they appear
; 1. Welcome Page
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
!insertmacro MUI_PAGE_WELCOME

; 2. License Page (if defined)
!if "${LICENSE}" != ""
  !define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
  !insertmacro MUI_PAGE_LICENSE "${LICENSE}"
!endif

; 3. Install mode (if it is set to `both`)
!if "${INSTALLMODE}" == "both"
  !define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
  !insertmacro MULTIUSER_PAGE_INSTALLMODE
!endif

; 4. Custom page to ask user if he wants to reinstall/uninstall
;    only if a previous installation was detected
Var ReinstallPageCheck
Page custom PageReinstall PageLeaveReinstall
Function PageReinstall
  ; Uninstall previous WiX installation if exists.
  ;
  ; A WiX installer stores the installation info in registry
  ; using a UUID and so we have to loop through all keys under
  ; `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`
  ; and check if `DisplayName` and `Publisher` keys match ${PRODUCTNAME} and ${MANUFACTURER}
  ;
  ; This has a potential issue that there maybe another installation that matches
  ; our ${PRODUCTNAME} and ${MANUFACTURER} but wasn't installed by our WiX installer,
  ; however, this should be fine since the user will have to confirm the uninstallation
  ; and they can chose to abort it if doesn't make sense.
  StrCpy $0 0
  wix_loop:
    EnumRegKey $1 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall" $0
    StrCmp $1 "" wix_loop_done ; Exit loop if there is no more keys to loop on
    IntOp $0 $0 + 1
    ReadRegStr $R0 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$1" "DisplayName"
    ReadRegStr $R1 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$1" "Publisher"
    StrCmp "$R0$R1" "${PRODUCTNAME}${MANUFACTURER}" 0 wix_loop
    ReadRegStr $R0 HKLM "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$1" "UninstallString"
    ${StrCase} $R1 $R0 "L"
    ${StrLoc} $R0 $R1 "msiexec" ">"
    StrCmp $R0 0 0 wix_loop_done
    StrCpy $WixMode 1
    StrCpy $R6 "SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$1"
    Goto compare_version
  wix_loop_done:

  ; Check if there is an existing installation, if not, abort the reinstall page
  ReadRegStr $R0 SHCTX "${UNINSTKEY}" ""
  ReadRegStr $R1 SHCTX "${UNINSTKEY}" "UninstallString"
  ${IfThen} "$R0$R1" == "" ${|} Abort ${|}

  ; Compare this installar version with the existing installation
  ; and modify the messages presented to the user accordingly
  compare_version:
  StrCpy $R4 "$(older)"
  ${If} $WixMode = 1
    ReadRegStr $R0 HKLM "$R6" "DisplayVersion"
  ${Else}
    ReadRegStr $R0 SHCTX "${UNINSTKEY}" "DisplayVersion"
  ${EndIf}
  ${IfThen} $R0 == "" ${|} StrCpy $R4 "$(unknown)" ${|}

  nsis_tauri_utils::SemverCompare "${VERSION}" $R0
  Pop $R0
  ; Reinstalling the same version
  ${If} $R0 = 0
    StrCpy $R1 "$(alreadyInstalledLong)"
    StrCpy $R2 "$(addOrReinstall)"
    StrCpy $R3 "$(uninstallApp)"
    !insertmacro MUI_HEADER_TEXT "$(alreadyInstalled)" "$(chooseMaintenanceOption)"
  ; Upgrading
  ${ElseIf} $R0 = 1
    StrCpy $R1 "$(olderOrUnknownVersionInstalled)"
    StrCpy $R2 "$(uninstallBeforeInstalling)"
    StrCpy $R3 "$(dontUninstall)"
    !insertmacro MUI_HEADER_TEXT "$(alreadyInstalled)" "$(choowHowToInstall)"
  ; Downgrading
  ${ElseIf} $R0 = -1
    StrCpy $R1 "$(newerVersionInstalled)"
    StrCpy $R2 "$(uninstallBeforeInstalling)"
    !if "${ALLOWDOWNGRADES}" == "true"
      StrCpy $R3 "$(dontUninstall)"
    !else
      StrCpy $R3 "$(dontUninstallDowngrade)"
    !endif
    !insertmacro MUI_HEADER_TEXT "$(alreadyInstalled)" "$(choowHowToInstall)"
  ${Else}
    Abort
  ${EndIf}

  ; Skip showing the page if passive
  ;
  ; Note that we don't call this earlier at the begining
  ; of this function because we need to populate some variables
  ; related to current installed version if detected and whether
  ; we are downgrading or not.
  ${If} $PassiveMode = 1
    Call PageLeaveReinstall
  ${Else}
    nsDialogs::Create 1018
    Pop $R4
    ${IfThen} $(^RTL) = 1 ${|} nsDialogs::SetRTL $(^RTL) ${|}

    ${NSD_CreateLabel} 0 0 100% 24u $R1
    Pop $R1

    ${NSD_CreateRadioButton} 30u 50u -30u 8u $R2
    Pop $R2
    ${NSD_OnClick} $R2 PageReinstallUpdateSelection

    ${NSD_CreateRadioButton} 30u 70u -30u 8u $R3
    Pop $R3
    ; Disable this radio button if downgrading and downgrades are disabled
    !if "${ALLOWDOWNGRADES}" == "false"
      ${IfThen} $R0 = -1 ${|} EnableWindow $R3 0 ${|}
    !endif
    ${NSD_OnClick} $R3 PageReinstallUpdateSelection

    ; Check the first radio button if this the first time
    ; we enter this page or if the second button wasn't
    ; selected the last time we were on this page
    ${If} $ReinstallPageCheck <> 2
      SendMessage $R2 ${BM_SETCHECK} ${BST_CHECKED} 0
    ${Else}
      SendMessage $R3 ${BM_SETCHECK} ${BST_CHECKED} 0
    ${EndIf}

    ${NSD_SetFocus} $R2
    nsDialogs::Show
  ${EndIf}
FunctionEnd
Function PageReinstallUpdateSelection
  ${NSD_GetState} $R2 $R1
  ${If} $R1 == ${BST_CHECKED}
    StrCpy $ReinstallPageCheck 1
  ${Else}
    StrCpy $ReinstallPageCheck 2
  ${EndIf}
FunctionEnd
Function PageLeaveReinstall
  ${NSD_GetState} $R2 $R1

  ; If migrating from Wix, always uninstall
  ${If} $WixMode = 1
    Goto reinst_uninstall
  ${EndIf}

  ; In update mode, always proceeds without uninstalling
  ${If} $UpdateMode = 1
    Goto reinst_done
  ${EndIf}

  ; $R0 holds whether same(0)/upgrading(1)/downgrading(-1) version
  ; $R1 holds the radio buttons state:
  ;   1 => first choice was selected
  ;   0 => second choice was selected
  ${If} $R0 = 0 ; Same version, proceed
    ${If} $R1 = 1              ; User chose to add/reinstall
      Goto reinst_done
    ${Else}                    ; User chose to uninstall
      Goto reinst_uninstall
    ${EndIf}
  ${ElseIf} $R0 = 1 ; Upgrading
    ${If} $R1 = 1              ; User chose to uninstall
      Goto reinst_uninstall
    ${Else}
      Goto reinst_done         ; User chose NOT to uninstall
    ${EndIf}
  ${ElseIf} $R0 = -1 ; Downgrading
    ${If} $R1 = 1              ; User chose to uninstall
      Goto reinst_uninstall
    ${Else}
      Goto reinst_done         ; User chose NOT to uninstall
    ${EndIf}
  ${EndIf}

  reinst_uninstall:
    HideWindow
    ClearErrors

    ${If} $WixMode = 1
      ReadRegStr $R1 HKLM "$R6" "UninstallString"
      ExecWait '$R1' $0
    ${Else}
      ReadRegStr $4 SHCTX "${MANUPRODUCTKEY}" ""
      ReadRegStr $R1 SHCTX "${UNINSTKEY}" "UninstallString"
      ${IfThen} $UpdateMode = 1 ${|} StrCpy $R1 "$R1 /UPDATE" ${|} ; append /UPDATE
      ${IfThen} $PassiveMode = 1 ${|} StrCpy $R1 "$R1 /P" ${|} ; append /P
      StrCpy $R1 "$R1 _?=$4" ; append uninstall directory
      ExecWait '$R1' $0
    ${EndIf}

    BringToFront

    ${IfThen} ${Errors} ${|} StrCpy $0 2 ${|} ; ExecWait failed, set fake exit code

    ${If} $0 <> 0
    ${OrIf} ${FileExists} "$INSTDIR\${MAINBINARYNAME}.exe"
      ; User cancelled wix uninstaller? return to select un/reinstall page
      ${If} $WixMode = 1
      ${AndIf} $0 = 1602
        Abort
      ${EndIf}

      ; User cancelled NSIS uninstaller? return to select un/reinstall page
      ${If} $0 = 1
        Abort
      ${EndIf}

      ; Other erros? show generic error message and return to select un/reinstall page
      MessageBox MB_ICONEXCLAMATION "$(unableToUninstall)"
      Abort
    ${EndIf}
  reinst_done:
FunctionEnd

; 5. Choose install directory page
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
!insertmacro MUI_PAGE_DIRECTORY

; 6. Start menu shortcut page
Var AppStartMenuFolder
!if "${STARTMENUFOLDER}" != ""
  !define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
  !define MUI_STARTMENUPAGE_DEFAULTFOLDER "${STARTMENUFOLDER}"
!else
  !define MUI_PAGE_CUSTOMFUNCTION_PRE Skip
!endif
!insertmacro MUI_PAGE_STARTMENU Application $AppStartMenuFolder

; 7. Installation page
!insertmacro MUI_PAGE_INSTFILES

; 8. Finish page
;
; Don't auto jump to finish page after installation page,
; because the installation page has useful info that can be used debug any issues with the installer.
!define MUI_FINISHPAGE_NOAUTOCLOSE
; Use show readme button in the finish page as a button create a desktop shortcut
!define MUI_FINISHPAGE_SHOWREADME
!define MUI_FINISHPAGE_SHOWREADME_TEXT "$(createDesktop)"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION CreateOrUpdateDesktopShortcut
; Show run app after installation.
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_FUNCTION RunMainBinary
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipIfPassive
!insertmacro MUI_PAGE_FINISH

Function RunMainBinary
  nsis_tauri_utils::RunAsUser "$INSTDIR\${MAINBINARYNAME}.exe" ""
FunctionEnd

; Uninstaller Pages
; 1. Confirm uninstall page
Var DeleteAppDataCheckbox
Var DeleteAppDataCheckboxState
!define /ifndef WS_EX_LAYOUTRTL         0x00400000
!define MUI_PAGE_CUSTOMFUNCTION_SHOW un.ConfirmShow
Function un.ConfirmShow ; Add add a `Delete app data` check box
  ; $1 inner dialog HWND
  ; $2 window DPI
  ; $3 style
  ; $4 x
  ; $5 y
  ; $6 width
  ; $7 height
  FindWindow $1 "#32770" "" $HWNDPARENT ; Find inner dialog
  System::Call "user32::GetDpiForWindow(p r1) i .r2"
  ${If} $(^RTL) = 1
    StrCpy $3 "${__NSD_CheckBox_EXSTYLE} | ${WS_EX_LAYOUTRTL}"
    IntOp $4 50 * $2
  ${Else}
    StrCpy $3 "${__NSD_CheckBox_EXSTYLE}"
    IntOp $4 0 * $2
  ${EndIf}
  IntOp $5 100 * $2
  IntOp $6 400 * $2
  IntOp $7 25 * $2
  IntOp $4 $4 / 96
  IntOp $5 $5 / 96
  IntOp $6 $6 / 96
  IntOp $7 $7 / 96
  System::Call 'user32::CreateWindowEx(i r3, w "${__NSD_CheckBox_CLASS}", w "$(deleteAppData)", i ${__NSD_CheckBox_STYLE}, i r4, i r5, i r6, i r7, p r1, i0, i0, i0) i .s'
  Pop $DeleteAppDataCheckbox
  SendMessage $HWNDPARENT ${WM_GETFONT} 0 0 $1
  SendMessage $DeleteAppDataCheckbox ${WM_SETFONT} $1 1
FunctionEnd
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE un.ConfirmLeave
Function un.ConfirmLeave
  SendMessage $DeleteAppDataCheckbox ${BM_GETCHECK} 0 0 $DeleteAppDataCheckboxState
FunctionEnd
!define MUI_PAGE_CUSTOMFUNCTION_PRE un.SkipIfPassive
!insertmacro MUI_UNPAGE_CONFIRM

; 2. Uninstalling Page
!insertmacro MUI_UNPAGE_INSTFILES

;Languages
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_RESERVEFILE_LANGDLL
  !include "A:\project\splat\src-tauri\target\release\nsis\x64\English.nsh"

Function .onInit
  ${GetOptions} $CMDLINE "/P" $PassiveMode
  ${IfNot} ${Errors}
    StrCpy $PassiveMode 1
  ${EndIf}

  ${GetOptions} $CMDLINE "/NS" $NoShortcutMode
  ${IfNot} ${Errors}
    StrCpy $NoShortcutMode 1
  ${EndIf}

  ${GetOptions} $CMDLINE "/UPDATE" $UpdateMode
  ${IfNot} ${Errors}
    StrCpy $UpdateMode 1
  ${EndIf}

  !if "${DISPLAYLANGUAGESELECTOR}" == "true"
    !insertmacro MUI_LANGDLL_DISPLAY
  !endif

  !insertmacro SetContext

  ${If} $INSTDIR == "${PLACEHOLDER_INSTALL_DIR}"
    ; Set default install location
    !if "${INSTALLMODE}" == "perMachine"
      ${If} ${RunningX64}
        !if "${ARCH}" == "x64"
          StrCpy $INSTDIR "$PROGRAMFILES64\${PRODUCTNAME}"
        !else if "${ARCH}" == "arm64"
          StrCpy $INSTDIR "$PROGRAMFILES64\${PRODUCTNAME}"
        !else
          StrCpy $INSTDIR "$PROGRAMFILES\${PRODUCTNAME}"
        !endif
      ${Else}
        StrCpy $INSTDIR "$PROGRAMFILES\${PRODUCTNAME}"
      ${EndIf}
    !else if "${INSTALLMODE}" == "currentUser"
      StrCpy $INSTDIR "$LOCALAPPDATA\${PRODUCTNAME}"
    !endif

    Call RestorePreviousInstallLocation
  ${EndIf}


  !if "${INSTALLMODE}" == "both"
    !insertmacro MULTIUSER_INIT
  !endif
FunctionEnd


Section EarlyChecks
  ; Abort silent installer if downgrades is disabled
  !if "${ALLOWDOWNGRADES}" == "false"
  ${If} ${Silent}
    ; If downgrading
    ${If} $R0 = -1
      System::Call 'kernel32::AttachConsole(i -1)i.r0'
      ${If} $0 <> 0
        System::Call 'kernel32::GetStdHandle(i -11)i.r0'
        System::call 'kernel32::SetConsoleTextAttribute(i r0, i 0x0004)' ; set red color
        FileWrite $0 "$(silentDowngrades)"
      ${EndIf}
      Abort
    ${EndIf}
  ${EndIf}
  !endif

SectionEnd

Section WebView2
  ; Check if Webview2 is already installed and skip this section
  ${If} ${RunningX64}
    ReadRegStr $4 HKLM "SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\${WEBVIEW2APPGUID}" "pv"
  ${Else}
    ReadRegStr $4 HKLM "SOFTWARE\Microsoft\EdgeUpdate\Clients\${WEBVIEW2APPGUID}" "pv"
  ${EndIf}
  ${If} $4 == ""
    ReadRegStr $4 HKCU "SOFTWARE\Microsoft\EdgeUpdate\Clients\${WEBVIEW2APPGUID}" "pv"
  ${EndIf}

  ${If} $4 == ""
    ; Webview2 installation
    ;
    ; Skip if updating
    ${If} $UpdateMode <> 1
      !if "${INSTALLWEBVIEW2MODE}" == "downloadBootstrapper"
        Delete "$TEMP\MicrosoftEdgeWebview2Setup.exe"
        DetailPrint "$(webview2Downloading)"
        NSISdl::download "https://go.microsoft.com/fwlink/p/?LinkId=2124703" "$TEMP\MicrosoftEdgeWebview2Setup.exe"
        Pop $0
        ${If} $0 == "success"
          DetailPrint "$(webview2DownloadSuccess)"
        ${Else}
          DetailPrint "$(webview2DownloadError)"
          Abort "$(webview2AbortError)"
        ${EndIf}
        StrCpy $6 "$TEMP\MicrosoftEdgeWebview2Setup.exe"
        Goto install_webview2
      !endif

      !if "${INSTALLWEBVIEW2MODE}" == "embedBootstrapper"
        Delete "$TEMP\MicrosoftEdgeWebview2Setup.exe"
        File "/oname=$TEMP\MicrosoftEdgeWebview2Setup.exe" "${WEBVIEW2BOOTSTRAPPERPATH}"
        DetailPrint "$(installingWebview2)"
        StrCpy $6 "$TEMP\MicrosoftEdgeWebview2Setup.exe"
        Goto install_webview2
      !endif

      !if "${INSTALLWEBVIEW2MODE}" == "offlineInstaller"
        Delete "$TEMP\MicrosoftEdgeWebView2RuntimeInstaller.exe"
        File "/oname=$TEMP\MicrosoftEdgeWebView2RuntimeInstaller.exe" "${WEBVIEW2INSTALLERPATH}"
        DetailPrint "$(installingWebview2)"
        StrCpy $6 "$TEMP\MicrosoftEdgeWebView2RuntimeInstaller.exe"
        Goto install_webview2
      !endif

      Goto webview2_done

      install_webview2:
        DetailPrint "$(installingWebview2)"
        ; $6 holds the path to the webview2 installer
        ExecWait "$6 ${WEBVIEW2INSTALLERARGS} /install" $1
        ${If} $1 = 0
          DetailPrint "$(webview2InstallSuccess)"
        ${Else}
          DetailPrint "$(webview2InstallError)"
          Abort "$(webview2AbortError)"
        ${EndIf}
      webview2_done:
    ${EndIf}
  ${Else}
    !if "${MINIMUMWEBVIEW2VERSION}" != ""
      ${VersionCompare} "${MINIMUMWEBVIEW2VERSION}" "$4" $R0
      ${If} $R0 = 1
        update_webview:
          DetailPrint "$(installingWebview2)"
          ${If} ${RunningX64}
            ReadRegStr $R1 HKLM "SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate" "path"
          ${Else}
            ReadRegStr $R1 HKLM "SOFTWARE\Microsoft\EdgeUpdate" "path"
          ${EndIf}
          ${If} $R1 == ""
            ReadRegStr $R1 HKCU "SOFTWARE\Microsoft\EdgeUpdate" "path"
          ${EndIf}
          ${If} $R1 != ""
            ; Chromium updater docs: https://source.chromium.org/chromium/chromium/src/+/main:docs/updater/user_manual.md
            ; Modified from "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft EdgeWebView\ModifyPath"
            ExecWait `"$R1" /install appguid=${WEBVIEW2APPGUID}&needsadmin=true` $1
            ${If} $1 = 0
              DetailPrint "$(webview2InstallSuccess)"
            ${Else}
              MessageBox MB_ICONEXCLAMATION|MB_ABORTRETRYIGNORE "$(webview2InstallError)" IDIGNORE ignore IDRETRY update_webview
              Quit
              ignore:
            ${EndIf}
          ${EndIf}
      ${EndIf}
    !endif
  ${EndIf}
SectionEnd

Section Install
  SetOutPath $INSTDIR

  !ifmacrodef NSIS_HOOK_PREINSTALL
    !insertmacro NSIS_HOOK_PREINSTALL
  !endif

  !insertmacro CheckIfAppIsRunning "${MAINBINARYNAME}.exe" "${PRODUCTNAME}"

  ; Copy main executable
  File "${MAINBINARYSRCPATH}"

  ; Copy resources
    CreateDirectory "$INSTDIR\engines\colmap\plugins\styles"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\tls"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\platforms"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\imageformats"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\imageformats"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\tls"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\iconengines"
    CreateDirectory "$INSTDIR\engines\colmap-cuda"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\styles"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\networkinformation"
    CreateDirectory "$INSTDIR\licenses"
    CreateDirectory "$INSTDIR\engines\brush"
    CreateDirectory "$INSTDIR\engines\ffmpeg"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\bin"
    CreateDirectory "$INSTDIR\engines"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\sqldrivers"
    CreateDirectory "$INSTDIR\"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\platforms"
    CreateDirectory "$INSTDIR\engines\colmap\bin"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\networkinformation"
    CreateDirectory "$INSTDIR\engines\colmap"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers"
    CreateDirectory "$INSTDIR\engines\colmap\plugins\generic"
    CreateDirectory "$INSTDIR\engines\colmap-cuda\plugins\generic"
    File /a "/oname=GENERATED_OUTPUTS.md" "A:\project\splat\src-tauri\..\GENERATED_OUTPUTS.md"
    File /a "/oname=LICENSE" "A:\project\splat\src-tauri\..\LICENSE"
    File /a "/oname=NOTICE" "A:\project\splat\src-tauri\..\NOTICE"
    File /a "/oname=TRADEMARK_POLICY.md" "A:\project\splat\src-tauri\..\TRADEMARK_POLICY.md"
    File /a "/oname=engines\brush\CHANGELOG.md" "A:\project\splat\src-tauri\..\engines\brush\CHANGELOG.md"
    File /a "/oname=engines\brush\LICENSE" "A:\project\splat\src-tauri\..\engines\brush\LICENSE"
    File /a "/oname=engines\brush\README.md" "A:\project\splat\src-tauri\..\engines\brush\README.md"
    File /a "/oname=engines\brush\brush_app.exe" "A:\project\splat\src-tauri\..\engines\brush\brush_app.exe"
    File /a "/oname=engines\colmap\COLMAP.bat" "A:\project\splat\src-tauri\..\engines\colmap\COLMAP.bat"
    File /a "/oname=engines\colmap\README.md" "A:\project\splat\src-tauri\..\engines\colmap\README.md"
    File /a "/oname=engines\colmap\RUN_TESTS.bat" "A:\project\splat\src-tauri\..\engines\colmap\RUN_TESTS.bat"
    File /a "/oname=engines\colmap\bin\Iex-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Iex-3_4.dll"
    File /a "/oname=engines\colmap\bin\IlmThread-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\IlmThread-3_4.dll"
    File /a "/oname=engines\colmap\bin\Imath-3_2.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Imath-3_2.dll"
    File /a "/oname=engines\colmap\bin\OpenColorIO_2_5.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenColorIO_2_5.dll"
    File /a "/oname=engines\colmap\bin\OpenEXR-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenEXR-3_4.dll"
    File /a "/oname=engines\colmap\bin\OpenEXRCore-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenEXRCore-3_4.dll"
    File /a "/oname=engines\colmap\bin\OpenEXRUtil-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenEXRUtil-3_4.dll"
    File /a "/oname=engines\colmap\bin\OpenImageIO.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenImageIO.dll"
    File /a "/oname=engines\colmap\bin\OpenImageIO_Util.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\OpenImageIO_Util.dll"
    File /a "/oname=engines\colmap\bin\Qt6Concurrent.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Concurrent.dll"
    File /a "/oname=engines\colmap\bin\Qt6Core.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Core.dll"
    File /a "/oname=engines\colmap\bin\Qt6DBus.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6DBus.dll"
    File /a "/oname=engines\colmap\bin\Qt6Gui.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Gui.dll"
    File /a "/oname=engines\colmap\bin\Qt6Network.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Network.dll"
    File /a "/oname=engines\colmap\bin\Qt6OpenGL.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6OpenGL.dll"
    File /a "/oname=engines\colmap\bin\Qt6OpenGLWidgets.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6OpenGLWidgets.dll"
    File /a "/oname=engines\colmap\bin\Qt6PrintSupport.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6PrintSupport.dll"
    File /a "/oname=engines\colmap\bin\Qt6Sql.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Sql.dll"
    File /a "/oname=engines\colmap\bin\Qt6Svg.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Svg.dll"
    File /a "/oname=engines\colmap\bin\Qt6SvgWidgets.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6SvgWidgets.dll"
    File /a "/oname=engines\colmap\bin\Qt6Test.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Test.dll"
    File /a "/oname=engines\colmap\bin\Qt6Widgets.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Widgets.dll"
    File /a "/oname=engines\colmap\bin\Qt6Xml.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\Qt6Xml.dll"
    File /a "/oname=engines\colmap\bin\absolute_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\absolute_pose_test.exe"
    File /a "/oname=engines\colmap\bin\affine_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\affine_transform_test.exe"
    File /a "/oname=engines\colmap\bin\alignment_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\alignment_test.exe"
    File /a "/oname=engines\colmap\bin\aliked_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\aliked_test.exe"
    File /a "/oname=engines\colmap\bin\amd.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\amd.dll"
    File /a "/oname=engines\colmap\bin\automatic_reconstruction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\automatic_reconstruction_test.exe"
    File /a "/oname=engines\colmap\bin\base_controller_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\base_controller_test.exe"
    File /a "/oname=engines\colmap\bin\base_option_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\base_option_manager_test.exe"
    File /a "/oname=engines\colmap\bin\bbox_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\bbox_test.exe"
    File /a "/oname=engines\colmap\bin\bitmap_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\bitmap_test.exe"
    File /a "/oname=engines\colmap\bin\boost_atomic-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_atomic-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_chrono-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_chrono-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_container-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_container-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_date_time-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_date_time-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_filesystem-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_filesystem-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_graph-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_graph-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_iostreams-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_iostreams-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_program_options-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_program_options-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_random-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_random-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_serialization-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_serialization-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_thread-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_thread-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\boost_wserialization-vc143-mt-x64-1_90.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\boost_wserialization-vc143-mt-x64-1_90.dll"
    File /a "/oname=engines\colmap\bin\brotlicommon.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\brotlicommon.dll"
    File /a "/oname=engines\colmap\bin\brotlidec.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\brotlidec.dll"
    File /a "/oname=engines\colmap\bin\brotlienc.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\brotlienc.dll"
    File /a "/oname=engines\colmap\bin\bundle_adjustment_ceres_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\bundle_adjustment_ceres_test.exe"
    File /a "/oname=engines\colmap\bin\bundle_adjustment_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\bundle_adjustment_test.exe"
    File /a "/oname=engines\colmap\bin\bz2.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\bz2.dll"
    File /a "/oname=engines\colmap\bin\cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\cache_test.exe"
    File /a "/oname=engines\colmap\bin\calibration_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\calibration_test.exe"
    File /a "/oname=engines\colmap\bin\camd.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\camd.dll"
    File /a "/oname=engines\colmap\bin\camera_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\camera_test.exe"
    File /a "/oname=engines\colmap\bin\ccolamd.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\ccolamd.dll"
    File /a "/oname=engines\colmap\bin\ceres.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\ceres.dll"
    File /a "/oname=engines\colmap\bin\cholmod.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\cholmod.dll"
    File /a "/oname=engines\colmap\bin\colamd.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\colamd.dll"
    File /a "/oname=engines\colmap\bin\colmap.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\colmap.exe"
    File /a "/oname=engines\colmap\bin\combination_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\combination_sampler_test.exe"
    File /a "/oname=engines\colmap\bin\connected_components_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\connected_components_test.exe"
    File /a "/oname=engines\colmap\bin\consistency_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\consistency_graph_test.exe"
    File /a "/oname=engines\colmap\bin\controller_thread_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\controller_thread_test.exe"
    File /a "/oname=engines\colmap\bin\coordinate_frame_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\coordinate_frame_test.exe"
    File /a "/oname=engines\colmap\bin\correspondence_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\correspondence_graph_test.exe"
    File /a "/oname=engines\colmap\bin\covariance_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\covariance_test.exe"
    File /a "/oname=engines\colmap\bin\database_cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\database_cache_test.exe"
    File /a "/oname=engines\colmap\bin\database_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\database_test.exe"
    File /a "/oname=engines\colmap\bin\dbus-1-3.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\dbus-1-3.dll"
    File /a "/oname=engines\colmap\bin\deflate.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\deflate.dll"
    File /a "/oname=engines\colmap\bin\depth_map_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\depth_map_test.exe"
    File /a "/oname=engines\colmap\bin\double-conversion.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\double-conversion.dll"
    File /a "/oname=engines\colmap\bin\eigen_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\eigen_matchers_test.exe"
    File /a "/oname=engines\colmap\bin\endian_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\endian_test.exe"
    File /a "/oname=engines\colmap\bin\enum_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\enum_utils_test.exe"
    File /a "/oname=engines\colmap\bin\essential_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\essential_matrix_test.exe"
    File /a "/oname=engines\colmap\bin\extractor_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\extractor_test.exe"
    File /a "/oname=engines\colmap\bin\feature_extraction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\feature_extraction_test.exe"
    File /a "/oname=engines\colmap\bin\feature_matching_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\feature_matching_test.exe"
    File /a "/oname=engines\colmap\bin\feature_matching_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\feature_matching_utils_test.exe"
    File /a "/oname=engines\colmap\bin\file_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\file_test.exe"
    File /a "/oname=engines\colmap\bin\fmt.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\fmt.dll"
    File /a "/oname=engines\colmap\bin\frame_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\frame_test.exe"
    File /a "/oname=engines\colmap\bin\freetype.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\freetype.dll"
    File /a "/oname=engines\colmap\bin\fundamental_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\fundamental_matrix_test.exe"
    File /a "/oname=engines\colmap\bin\fusion_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\fusion_test.exe"
    File /a "/oname=engines\colmap\bin\generalized_absolute_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\generalized_absolute_pose_test.exe"
    File /a "/oname=engines\colmap\bin\generalized_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\generalized_pose_test.exe"
    File /a "/oname=engines\colmap\bin\generalized_relative_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\generalized_relative_pose_test.exe"
    File /a "/oname=engines\colmap\bin\geometry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\geometry_test.exe"
    File /a "/oname=engines\colmap\bin\gflags.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gflags.dll"
    File /a "/oname=engines\colmap\bin\glew32.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\glew32.dll"
    File /a "/oname=engines\colmap\bin\global_mapper_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\global_mapper_test.exe"
    File /a "/oname=engines\colmap\bin\global_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\global_pipeline_test.exe"
    File /a "/oname=engines\colmap\bin\global_positioning_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\global_positioning_test.exe"
    File /a "/oname=engines\colmap\bin\glog.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\glog.dll"
    File /a "/oname=engines\colmap\bin\gmock.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gmock.dll"
    File /a "/oname=engines\colmap\bin\gmock_main.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gmock_main.dll"
    File /a "/oname=engines\colmap\bin\gmp-10.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gmp-10.dll"
    File /a "/oname=engines\colmap\bin\gmpxx-4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gmpxx-4.dll"
    File /a "/oname=engines\colmap\bin\gps_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\gps_test.exe"
    File /a "/oname=engines\colmap\bin\graph_cut_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\graph_cut_test.exe"
    File /a "/oname=engines\colmap\bin\gravity_refinement_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\gravity_refinement_test.exe"
    File /a "/oname=engines\colmap\bin\gtest.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gtest.dll"
    File /a "/oname=engines\colmap\bin\gtest_main.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\gtest_main.dll"
    File /a "/oname=engines\colmap\bin\harfbuzz-subset.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\harfbuzz-subset.dll"
    File /a "/oname=engines\colmap\bin\harfbuzz.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\harfbuzz.dll"
    File /a "/oname=engines\colmap\bin\hierarchical_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\hierarchical_pipeline_test.exe"
    File /a "/oname=engines\colmap\bin\homography_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\homography_matrix_test.exe"
    File /a "/oname=engines\colmap\bin\icudt78.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\icudt78.dll"
    File /a "/oname=engines\colmap\bin\icuin78.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\icuin78.dll"
    File /a "/oname=engines\colmap\bin\icuio78.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\icuio78.dll"
    File /a "/oname=engines\colmap\bin\icutu78.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\icutu78.dll"
    File /a "/oname=engines\colmap\bin\icuuc78.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\icuuc78.dll"
    File /a "/oname=engines\colmap\bin\image_reader_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\image_reader_test.exe"
    File /a "/oname=engines\colmap\bin\image_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\image_test.exe"
    File /a "/oname=engines\colmap\bin\incremental_mapper_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\incremental_mapper_test.exe"
    File /a "/oname=engines\colmap\bin\incremental_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\incremental_pipeline_test.exe"
    File /a "/oname=engines\colmap\bin\incremental_triangulator_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\incremental_triangulator_test.exe"
    File /a "/oname=engines\colmap\bin\index_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\index_test.exe"
    File /a "/oname=engines\colmap\bin\inverted_file_entry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\inverted_file_entry_test.exe"
    File /a "/oname=engines\colmap\bin\jasper.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\jasper.dll"
    File /a "/oname=engines\colmap\bin\jpeg62.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\jpeg62.dll"
    File /a "/oname=engines\colmap\bin\least_absolute_deviations_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\least_absolute_deviations_test.exe"
    File /a "/oname=engines\colmap\bin\legacy.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\legacy.dll"
    File /a "/oname=engines\colmap\bin\libcrypto-3-x64.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libcrypto-3-x64.dll"
    File /a "/oname=engines\colmap\bin\libcurl.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libcurl.dll"
    File /a "/oname=engines\colmap\bin\libecpg.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libecpg.dll"
    File /a "/oname=engines\colmap\bin\libecpg_compat.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libecpg_compat.dll"
    File /a "/oname=engines\colmap\bin\libexpat.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libexpat.dll"
    File /a "/oname=engines\colmap\bin\libgcc_s_seh-1.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libgcc_s_seh-1.dll"
    File /a "/oname=engines\colmap\bin\libgfortran-5.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libgfortran-5.dll"
    File /a "/oname=engines\colmap\bin\liblapack.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\liblapack.dll"
    File /a "/oname=engines\colmap\bin\liblzma.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\liblzma.dll"
    File /a "/oname=engines\colmap\bin\libpgtypes.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libpgtypes.dll"
    File /a "/oname=engines\colmap\bin\libpng16.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libpng16.dll"
    File /a "/oname=engines\colmap\bin\libpq.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libpq.dll"
    File /a "/oname=engines\colmap\bin\libquadmath-0.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libquadmath-0.dll"
    File /a "/oname=engines\colmap\bin\libssl-3-x64.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libssl-3-x64.dll"
    File /a "/oname=engines\colmap\bin\libwinpthread-1.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\libwinpthread-1.dll"
    File /a "/oname=engines\colmap\bin\line_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\line_test.exe"
    File /a "/oname=engines\colmap\bin\logging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\logging_test.exe"
    File /a "/oname=engines\colmap\bin\loransac_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\loransac_test.exe"
    File /a "/oname=engines\colmap\bin\lz4.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\lz4.dll"
    File /a "/oname=engines\colmap\bin\mat_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\mat_test.exe"
    File /a "/oname=engines\colmap\bin\matcher_cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\matcher_cache_test.exe"
    File /a "/oname=engines\colmap\bin\matcher_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\matcher_test.exe"
    File /a "/oname=engines\colmap\bin\math_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\math_test.exe"
    File /a "/oname=engines\colmap\bin\matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\matrix_test.exe"
    File /a "/oname=engines\colmap\bin\md4c-html.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\md4c-html.dll"
    File /a "/oname=engines\colmap\bin\md4c.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\md4c.dll"
    File /a "/oname=engines\colmap\bin\mesh_simplification_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\mesh_simplification_test.exe"
    File /a "/oname=engines\colmap\bin\meshing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\meshing_test.exe"
    File /a "/oname=engines\colmap\bin\misc_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\misc_test.exe"
    File /a "/oname=engines\colmap\bin\model_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\model_test.exe"
    File /a "/oname=engines\colmap\bin\models_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\models_test.exe"
    File /a "/oname=engines\colmap\bin\motion_averaging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\motion_averaging_test.exe"
    File /a "/oname=engines\colmap\bin\mpfr-6.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\mpfr-6.dll"
    File /a "/oname=engines\colmap\bin\normal_map_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\normal_map_test.exe"
    File /a "/oname=engines\colmap\bin\normalization_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\normalization_test.exe"
    File /a "/oname=engines\colmap\bin\observation_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\observation_manager_test.exe"
    File /a "/oname=engines\colmap\bin\onnx_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\onnx_matchers_test.exe"
    File /a "/oname=engines\colmap\bin\onnxruntime.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\onnxruntime.dll"
    File /a "/oname=engines\colmap\bin\onnxruntime_providers_shared.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\onnxruntime_providers_shared.dll"
    File /a "/oname=engines\colmap\bin\openblas.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\openblas.dll"
    File /a "/oname=engines\colmap\bin\opengl_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\opengl_utils_test.exe"
    File /a "/oname=engines\colmap\bin\openjph.0.26.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\openjph.0.26.dll"
    File /a "/oname=engines\colmap\bin\option_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\option_manager_test.exe"
    File /a "/oname=engines\colmap\bin\pairing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\pairing_test.exe"
    File /a "/oname=engines\colmap\bin\pcre2-16.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\pcre2-16.dll"
    File /a "/oname=engines\colmap\bin\pcre2-32.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\pcre2-32.dll"
    File /a "/oname=engines\colmap\bin\pcre2-8.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\pcre2-8.dll"
    File /a "/oname=engines\colmap\bin\pcre2-posix.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\pcre2-posix.dll"
    File /a "/oname=engines\colmap\bin\pkgconf-7.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\pkgconf-7.dll"
    File /a "/oname=engines\colmap\bin\ply_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\ply_test.exe"
    File /a "/oname=engines\colmap\bin\point2d_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\point2d_test.exe"
    File /a "/oname=engines\colmap\bin\point3d_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\point3d_test.exe"
    File /a "/oname=engines\colmap\bin\polynomial_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\polynomial_test.exe"
    File /a "/oname=engines\colmap\bin\pose_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\pose_graph_test.exe"
    File /a "/oname=engines\colmap\bin\pose_prior_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\pose_prior_test.exe"
    File /a "/oname=engines\colmap\bin\pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\pose_test.exe"
    File /a "/oname=engines\colmap\bin\poselib_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\poselib_utils_test.exe"
    File /a "/oname=engines\colmap\bin\progressive_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\progressive_sampler_test.exe"
    File /a "/oname=engines\colmap\bin\projection_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\projection_test.exe"
    File /a "/oname=engines\colmap\bin\random_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\random_sampler_test.exe"
    File /a "/oname=engines\colmap\bin\random_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\random_test.exe"
    File /a "/oname=engines\colmap\bin\ransac_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\ransac_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_clustering_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_clustering_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_io_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_io_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_manager_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_matchers_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_pruning_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_pruning_test.exe"
    File /a "/oname=engines\colmap\bin\reconstruction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reconstruction_test.exe"
    File /a "/oname=engines\colmap\bin\reprojection_error_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\reprojection_error_test.exe"
    File /a "/oname=engines\colmap\bin\rig_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\rig_test.exe"
    File /a "/oname=engines\colmap\bin\rigid3_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\rigid3_matchers_test.exe"
    File /a "/oname=engines\colmap\bin\rigid3_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\rigid3_test.exe"
    File /a "/oname=engines\colmap\bin\rotation_averaging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\rotation_averaging_test.exe"
    File /a "/oname=engines\colmap\bin\sampson_error_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\sampson_error_test.exe"
    File /a "/oname=engines\colmap\bin\scene_clustering_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\scene_clustering_test.exe"
    File /a "/oname=engines\colmap\bin\sift_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\sift_test.exe"
    File /a "/oname=engines\colmap\bin\sim3_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\sim3_matchers_test.exe"
    File /a "/oname=engines\colmap\bin\sim3_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\sim3_test.exe"
    File /a "/oname=engines\colmap\bin\similarity_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\similarity_transform_test.exe"
    File /a "/oname=engines\colmap\bin\spanning_tree_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\spanning_tree_test.exe"
    File /a "/oname=engines\colmap\bin\spqr.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\spqr.dll"
    File /a "/oname=engines\colmap\bin\sprt_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\sprt_test.exe"
    File /a "/oname=engines\colmap\bin\sqlite3.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\sqlite3.dll"
    File /a "/oname=engines\colmap\bin\string_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\string_test.exe"
    File /a "/oname=engines\colmap\bin\suitesparseconfig.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\suitesparseconfig.dll"
    File /a "/oname=engines\colmap\bin\support_measurement_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\support_measurement_test.exe"
    File /a "/oname=engines\colmap\bin\synthetic_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\synthetic_test.exe"
    File /a "/oname=engines\colmap\bin\texture_mapping_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\texture_mapping_test.exe"
    File /a "/oname=engines\colmap\bin\threading_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\threading_test.exe"
    File /a "/oname=engines\colmap\bin\tiff.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\tiff.dll"
    File /a "/oname=engines\colmap\bin\timer_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\timer_test.exe"
    File /a "/oname=engines\colmap\bin\track_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\track_test.exe"
    File /a "/oname=engines\colmap\bin\translation_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\translation_transform_test.exe"
    File /a "/oname=engines\colmap\bin\triangulation_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\triangulation_test.exe"
    File /a "/oname=engines\colmap\bin\turbojpeg.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\turbojpeg.dll"
    File /a "/oname=engines\colmap\bin\two_view_geometry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\two_view_geometry_test.exe"
    File /a "/oname=engines\colmap\bin\types_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\types_test.exe"
    File /a "/oname=engines\colmap\bin\undistorters_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\undistorters_test.exe"
    File /a "/oname=engines\colmap\bin\undistortion_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\undistortion_test.exe"
    File /a "/oname=engines\colmap\bin\union_find_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\union_find_test.exe"
    File /a "/oname=engines\colmap\bin\utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\utils_test.exe"
    File /a "/oname=engines\colmap\bin\version_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\version_test.exe"
    File /a "/oname=engines\colmap\bin\view_graph_calibration_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\view_graph_calibration_test.exe"
    File /a "/oname=engines\colmap\bin\visibility_pyramid_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\visibility_pyramid_test.exe"
    File /a "/oname=engines\colmap\bin\visual_index_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\visual_index_test.exe"
    File /a "/oname=engines\colmap\bin\vote_and_verify_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\vote_and_verify_test.exe"
    File /a "/oname=engines\colmap\bin\warp_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\warp_test.exe"
    File /a "/oname=engines\colmap\bin\workspace_test.exe" "A:\project\splat\src-tauri\..\engines\colmap\bin\workspace_test.exe"
    File /a "/oname=engines\colmap\bin\yaml-cpp.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\yaml-cpp.dll"
    File /a "/oname=engines\colmap\bin\zlib1.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\zlib1.dll"
    File /a "/oname=engines\colmap\bin\zstd.dll" "A:\project\splat\src-tauri\..\engines\colmap\bin\zstd.dll"
    File /a "/oname=engines\colmap\plugins\generic\qtuiotouchplugin.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\generic\qtuiotouchplugin.dll"
    File /a "/oname=engines\colmap\plugins\generic\qtuiotouchplugin.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\generic\qtuiotouchplugin.pdb"
    File /a "/oname=engines\colmap\plugins\imageformats\qgif.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qgif.dll"
    File /a "/oname=engines\colmap\plugins\imageformats\qgif.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qgif.pdb"
    File /a "/oname=engines\colmap\plugins\imageformats\qico.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qico.dll"
    File /a "/oname=engines\colmap\plugins\imageformats\qico.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qico.pdb"
    File /a "/oname=engines\colmap\plugins\imageformats\qjpeg.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qjpeg.dll"
    File /a "/oname=engines\colmap\plugins\imageformats\qjpeg.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\imageformats\qjpeg.pdb"
    File /a "/oname=engines\colmap\plugins\networkinformation\qnetworklistmanager.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\networkinformation\qnetworklistmanager.dll"
    File /a "/oname=engines\colmap\plugins\networkinformation\qnetworklistmanager.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\networkinformation\qnetworklistmanager.pdb"
    File /a "/oname=engines\colmap\plugins\platforms\qdirect2d.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qdirect2d.dll"
    File /a "/oname=engines\colmap\plugins\platforms\qdirect2d.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qdirect2d.pdb"
    File /a "/oname=engines\colmap\plugins\platforms\qminimal.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qminimal.dll"
    File /a "/oname=engines\colmap\plugins\platforms\qminimal.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qminimal.pdb"
    File /a "/oname=engines\colmap\plugins\platforms\qoffscreen.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qoffscreen.dll"
    File /a "/oname=engines\colmap\plugins\platforms\qoffscreen.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qoffscreen.pdb"
    File /a "/oname=engines\colmap\plugins\platforms\qwindows.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qwindows.dll"
    File /a "/oname=engines\colmap\plugins\platforms\qwindows.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\platforms\qwindows.pdb"
    File /a "/oname=engines\colmap\plugins\sqldrivers\qsqlite.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\sqldrivers\qsqlite.dll"
    File /a "/oname=engines\colmap\plugins\sqldrivers\qsqlite.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\sqldrivers\qsqlite.pdb"
    File /a "/oname=engines\colmap\plugins\sqldrivers\qsqlpsql.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\sqldrivers\qsqlpsql.dll"
    File /a "/oname=engines\colmap\plugins\sqldrivers\qsqlpsql.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\sqldrivers\qsqlpsql.pdb"
    File /a "/oname=engines\colmap\plugins\styles\qmodernwindowsstyle.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\styles\qmodernwindowsstyle.dll"
    File /a "/oname=engines\colmap\plugins\styles\qmodernwindowsstyle.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\styles\qmodernwindowsstyle.pdb"
    File /a "/oname=engines\colmap\plugins\tls\qcertonlybackend.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qcertonlybackend.dll"
    File /a "/oname=engines\colmap\plugins\tls\qcertonlybackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qcertonlybackend.pdb"
    File /a "/oname=engines\colmap\plugins\tls\qopensslbackend.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qopensslbackend.dll"
    File /a "/oname=engines\colmap\plugins\tls\qopensslbackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qopensslbackend.pdb"
    File /a "/oname=engines\colmap\plugins\tls\qschannelbackend.dll" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qschannelbackend.dll"
    File /a "/oname=engines\colmap\plugins\tls\qschannelbackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap\plugins\tls\qschannelbackend.pdb"
    File /a "/oname=engines\colmap-cuda\COLMAP.bat" "A:\project\splat\src-tauri\..\engines\colmap-cuda\COLMAP.bat"
    File /a "/oname=engines\colmap-cuda\RUN_TESTS.bat" "A:\project\splat\src-tauri\..\engines\colmap-cuda\RUN_TESTS.bat"
    File /a "/oname=engines\colmap-cuda\bin\Iex-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Iex-3_4.dll"
    File /a "/oname=engines\colmap-cuda\bin\IlmThread-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\IlmThread-3_4.dll"
    File /a "/oname=engines\colmap-cuda\bin\Imath-3_2.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Imath-3_2.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenColorIO_2_5.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenColorIO_2_5.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenEXR-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenEXR-3_4.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenEXRCore-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenEXRCore-3_4.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenEXRUtil-3_4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenEXRUtil-3_4.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenImageIO.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenImageIO.dll"
    File /a "/oname=engines\colmap-cuda\bin\OpenImageIO_Util.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\OpenImageIO_Util.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Concurrent.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Concurrent.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Core.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Core.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6DBus.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6DBus.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Gui.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Gui.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Network.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Network.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6OpenGL.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6OpenGL.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6OpenGLWidgets.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6OpenGLWidgets.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6PrintSupport.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6PrintSupport.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Sql.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Sql.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Svg.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Svg.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6SvgWidgets.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6SvgWidgets.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Test.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Test.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Widgets.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Widgets.dll"
    File /a "/oname=engines\colmap-cuda\bin\Qt6Xml.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\Qt6Xml.dll"
    File /a "/oname=engines\colmap-cuda\bin\absolute_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\absolute_pose_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\advancing_front_meshing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\advancing_front_meshing_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\affine_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\affine_transform_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\alignment_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\alignment_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\aliked_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\aliked_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\amd.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\amd.dll"
    File /a "/oname=engines\colmap-cuda\bin\automatic_reconstruction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\automatic_reconstruction_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\base_controller_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\base_controller_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\base_option_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\base_option_manager_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\bbox_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\bbox_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\bitmap_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\bitmap_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\boost_atomic-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_atomic-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_chrono-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_chrono-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_container-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_container-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_date_time-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_date_time-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_filesystem-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_filesystem-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_graph-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_graph-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_iostreams-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_iostreams-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_program_options-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_program_options-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_random-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_random-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_serialization-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_serialization-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_thread-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_thread-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\boost_wserialization-vc145-mt-x64-1_91.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\boost_wserialization-vc145-mt-x64-1_91.dll"
    File /a "/oname=engines\colmap-cuda\bin\brotlicommon.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\brotlicommon.dll"
    File /a "/oname=engines\colmap-cuda\bin\brotlidec.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\brotlidec.dll"
    File /a "/oname=engines\colmap-cuda\bin\brotlienc.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\brotlienc.dll"
    File /a "/oname=engines\colmap-cuda\bin\bundle_adjustment_ceres_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\bundle_adjustment_ceres_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\bundle_adjustment_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\bundle_adjustment_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\bz2.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\bz2.dll"
    File /a "/oname=engines\colmap-cuda\bin\cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\cache_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\calibration_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\calibration_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\camd.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\camd.dll"
    File /a "/oname=engines\colmap-cuda\bin\camera_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\camera_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\ccolamd.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\ccolamd.dll"
    File /a "/oname=engines\colmap-cuda\bin\ceres.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\ceres.dll"
    File /a "/oname=engines\colmap-cuda\bin\cholmod.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\cholmod.dll"
    File /a "/oname=engines\colmap-cuda\bin\colamd.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\colamd.dll"
    File /a "/oname=engines\colmap-cuda\bin\colmap.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\colmap.exe"
    File /a "/oname=engines\colmap-cuda\bin\combination_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\combination_sampler_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\connected_components_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\connected_components_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\consistency_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\consistency_graph_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\controller_thread_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\controller_thread_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\coordinate_frame_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\coordinate_frame_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\correspondence_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\correspondence_graph_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\covariance_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\covariance_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\database_cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\database_cache_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\database_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\database_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\dbus-1-3.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\dbus-1-3.dll"
    File /a "/oname=engines\colmap-cuda\bin\deflate.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\deflate.dll"
    File /a "/oname=engines\colmap-cuda\bin\delaunay_meshing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\delaunay_meshing_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\depth_map_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\depth_map_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\double-conversion.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\double-conversion.dll"
    File /a "/oname=engines\colmap-cuda\bin\eigen_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\eigen_matchers_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\endian_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\endian_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\enum_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\enum_utils_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\essential_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\essential_matrix_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\extractor_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\extractor_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\feature_extraction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\feature_extraction_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\feature_matching_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\feature_matching_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\feature_matching_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\feature_matching_utils_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\file_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\file_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\fmt.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\fmt.dll"
    File /a "/oname=engines\colmap-cuda\bin\frame_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\frame_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\freetype.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\freetype.dll"
    File /a "/oname=engines\colmap-cuda\bin\fundamental_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\fundamental_matrix_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\fusion_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\fusion_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\generalized_absolute_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\generalized_absolute_pose_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\generalized_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\generalized_pose_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\generalized_relative_pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\generalized_relative_pose_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\geometry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\geometry_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\gflags.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gflags.dll"
    File /a "/oname=engines\colmap-cuda\bin\glew32.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\glew32.dll"
    File /a "/oname=engines\colmap-cuda\bin\global_mapper_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\global_mapper_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\global_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\global_pipeline_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\global_positioning_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\global_positioning_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\glog.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\glog.dll"
    File /a "/oname=engines\colmap-cuda\bin\gmock.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gmock.dll"
    File /a "/oname=engines\colmap-cuda\bin\gmock_main.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gmock_main.dll"
    File /a "/oname=engines\colmap-cuda\bin\gmp-10.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gmp-10.dll"
    File /a "/oname=engines\colmap-cuda\bin\gmpxx-4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gmpxx-4.dll"
    File /a "/oname=engines\colmap-cuda\bin\gps_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gps_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\gpu_mat_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gpu_mat_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\graph_cut_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\graph_cut_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\gravity_refinement_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gravity_refinement_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\gtest.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gtest.dll"
    File /a "/oname=engines\colmap-cuda\bin\gtest_main.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\gtest_main.dll"
    File /a "/oname=engines\colmap-cuda\bin\harfbuzz-gpu.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\harfbuzz-gpu.dll"
    File /a "/oname=engines\colmap-cuda\bin\harfbuzz-raster.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\harfbuzz-raster.dll"
    File /a "/oname=engines\colmap-cuda\bin\harfbuzz-subset.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\harfbuzz-subset.dll"
    File /a "/oname=engines\colmap-cuda\bin\harfbuzz-vector.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\harfbuzz-vector.dll"
    File /a "/oname=engines\colmap-cuda\bin\harfbuzz.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\harfbuzz.dll"
    File /a "/oname=engines\colmap-cuda\bin\hierarchical_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\hierarchical_pipeline_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\homography_matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\homography_matrix_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\icudt78.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\icudt78.dll"
    File /a "/oname=engines\colmap-cuda\bin\icuin78.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\icuin78.dll"
    File /a "/oname=engines\colmap-cuda\bin\icuio78.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\icuio78.dll"
    File /a "/oname=engines\colmap-cuda\bin\icutu78.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\icutu78.dll"
    File /a "/oname=engines\colmap-cuda\bin\icuuc78.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\icuuc78.dll"
    File /a "/oname=engines\colmap-cuda\bin\image_reader_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\image_reader_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\image_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\image_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\incremental_mapper_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\incremental_mapper_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\incremental_pipeline_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\incremental_pipeline_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\incremental_triangulator_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\incremental_triangulator_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\index_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\index_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\inverted_file_entry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\inverted_file_entry_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\jasper.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\jasper.dll"
    File /a "/oname=engines\colmap-cuda\bin\jpeg62.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\jpeg62.dll"
    File /a "/oname=engines\colmap-cuda\bin\least_absolute_deviations_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\least_absolute_deviations_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\legacy.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\legacy.dll"
    File /a "/oname=engines\colmap-cuda\bin\libcrypto-3-x64.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libcrypto-3-x64.dll"
    File /a "/oname=engines\colmap-cuda\bin\libcurl.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libcurl.dll"
    File /a "/oname=engines\colmap-cuda\bin\libecpg.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libecpg.dll"
    File /a "/oname=engines\colmap-cuda\bin\libecpg_compat.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libecpg_compat.dll"
    File /a "/oname=engines\colmap-cuda\bin\libexpat.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libexpat.dll"
    File /a "/oname=engines\colmap-cuda\bin\libgcc_s_seh-1.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libgcc_s_seh-1.dll"
    File /a "/oname=engines\colmap-cuda\bin\libgfortran-5.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libgfortran-5.dll"
    File /a "/oname=engines\colmap-cuda\bin\liblapack.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\liblapack.dll"
    File /a "/oname=engines\colmap-cuda\bin\liblzma.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\liblzma.dll"
    File /a "/oname=engines\colmap-cuda\bin\libpgtypes.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libpgtypes.dll"
    File /a "/oname=engines\colmap-cuda\bin\libpng16.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libpng16.dll"
    File /a "/oname=engines\colmap-cuda\bin\libpq.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libpq.dll"
    File /a "/oname=engines\colmap-cuda\bin\libquadmath-0.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libquadmath-0.dll"
    File /a "/oname=engines\colmap-cuda\bin\libssl-3-x64.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libssl-3-x64.dll"
    File /a "/oname=engines\colmap-cuda\bin\libwinpthread-1.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\libwinpthread-1.dll"
    File /a "/oname=engines\colmap-cuda\bin\line_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\line_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\logging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\logging_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\loransac_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\loransac_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\lz4.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\lz4.dll"
    File /a "/oname=engines\colmap-cuda\bin\mat_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\mat_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\matcher_cache_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\matcher_cache_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\matcher_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\matcher_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\math_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\math_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\matrix_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\matrix_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\md4c-html.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\md4c-html.dll"
    File /a "/oname=engines\colmap-cuda\bin\md4c.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\md4c.dll"
    File /a "/oname=engines\colmap-cuda\bin\mesh_simplification_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\mesh_simplification_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\misc_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\misc_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\model_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\model_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\models_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\models_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\motion_averaging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\motion_averaging_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\mpfr-6.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\mpfr-6.dll"
    File /a "/oname=engines\colmap-cuda\bin\normal_map_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\normal_map_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\normalization_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\normalization_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\observation_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\observation_manager_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\onnx_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\onnx_matchers_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\onnxruntime.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\onnxruntime.dll"
    File /a "/oname=engines\colmap-cuda\bin\onnxruntime_providers_cuda.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\onnxruntime_providers_cuda.dll"
    File /a "/oname=engines\colmap-cuda\bin\onnxruntime_providers_shared.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\onnxruntime_providers_shared.dll"
    File /a "/oname=engines\colmap-cuda\bin\openblas.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\openblas.dll"
    File /a "/oname=engines\colmap-cuda\bin\opengl_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\opengl_utils_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\openjph.0.28.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\openjph.0.28.dll"
    File /a "/oname=engines\colmap-cuda\bin\option_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\option_manager_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\pairing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pairing_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\pcre2-16.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pcre2-16.dll"
    File /a "/oname=engines\colmap-cuda\bin\pcre2-32.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pcre2-32.dll"
    File /a "/oname=engines\colmap-cuda\bin\pcre2-8.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pcre2-8.dll"
    File /a "/oname=engines\colmap-cuda\bin\pcre2-posix.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pcre2-posix.dll"
    File /a "/oname=engines\colmap-cuda\bin\ply_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\ply_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\point2d_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\point2d_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\point3d_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\point3d_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\poisson_meshing_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\poisson_meshing_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\polynomial_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\polynomial_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\pose_graph_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pose_graph_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\pose_prior_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pose_prior_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\pose_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\pose_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\poselib_utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\poselib_utils_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\progressive_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\progressive_sampler_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\projection_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\projection_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\random_sampler_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\random_sampler_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\random_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\random_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\ransac_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\ransac_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_clustering_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_clustering_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_io_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_io_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_manager_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_manager_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_matchers_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_pruning_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_pruning_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reconstruction_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reconstruction_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\reprojection_error_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\reprojection_error_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\rig_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\rig_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\rigid3_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\rigid3_matchers_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\rigid3_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\rigid3_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\rotation_averaging_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\rotation_averaging_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sampson_error_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sampson_error_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\scene_clustering_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\scene_clustering_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sift_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sift_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sim3_matchers_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sim3_matchers_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sim3_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sim3_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\similarity_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\similarity_transform_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\spanning_tree_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\spanning_tree_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sparse_cholesky_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sparse_cholesky_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\spqr.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\spqr.dll"
    File /a "/oname=engines\colmap-cuda\bin\sprt_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sprt_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\sqlite3.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\sqlite3.dll"
    File /a "/oname=engines\colmap-cuda\bin\string_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\string_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\suitesparseconfig.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\suitesparseconfig.dll"
    File /a "/oname=engines\colmap-cuda\bin\support_measurement_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\support_measurement_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\synthetic_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\synthetic_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\texture_mapping_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\texture_mapping_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\threading_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\threading_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\tiff.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\tiff.dll"
    File /a "/oname=engines\colmap-cuda\bin\timer_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\timer_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\track_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\track_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\translation_transform_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\translation_transform_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\triangulation_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\triangulation_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\turbojpeg.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\turbojpeg.dll"
    File /a "/oname=engines\colmap-cuda\bin\two_view_geometry_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\two_view_geometry_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\types_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\types_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\undistorters_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\undistorters_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\undistortion_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\undistortion_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\union_find_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\union_find_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\utils_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\utils_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\version_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\version_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\view_graph_calibration_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\view_graph_calibration_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\visibility_pyramid_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\visibility_pyramid_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\visual_index_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\visual_index_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\vote_and_verify_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\vote_and_verify_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\warp_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\warp_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\workspace_test.exe" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\workspace_test.exe"
    File /a "/oname=engines\colmap-cuda\bin\yaml-cpp.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\yaml-cpp.dll"
    File /a "/oname=engines\colmap-cuda\bin\z.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\z.dll"
    File /a "/oname=engines\colmap-cuda\bin\zstd.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\bin\zstd.dll"
    File /a "/oname=engines\colmap-cuda\plugins\generic\qtuiotouchplugin.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\generic\qtuiotouchplugin.dll"
    File /a "/oname=engines\colmap-cuda\plugins\generic\qtuiotouchplugin.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\generic\qtuiotouchplugin.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\iconengines\qsvgicon.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\iconengines\qsvgicon.dll"
    File /a "/oname=engines\colmap-cuda\plugins\iconengines\qsvgicon.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\iconengines\qsvgicon.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qgif.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qgif.dll"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qgif.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qgif.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qico.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qico.dll"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qico.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qico.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qjpeg.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qjpeg.dll"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qjpeg.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qjpeg.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qsvg.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qsvg.dll"
    File /a "/oname=engines\colmap-cuda\plugins\imageformats\qsvg.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\imageformats\qsvg.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.dll"
    File /a "/oname=engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qdirect2d.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qdirect2d.dll"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qdirect2d.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qdirect2d.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qminimal.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qminimal.dll"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qminimal.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qminimal.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qoffscreen.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qoffscreen.dll"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qoffscreen.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qoffscreen.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qwindows.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qwindows.dll"
    File /a "/oname=engines\colmap-cuda\plugins\platforms\qwindows.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\platforms\qwindows.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\sqldrivers\qsqlite.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\sqldrivers\qsqlite.dll"
    File /a "/oname=engines\colmap-cuda\plugins\sqldrivers\qsqlite.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\sqldrivers\qsqlite.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.dll"
    File /a "/oname=engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.dll"
    File /a "/oname=engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qcertonlybackend.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qcertonlybackend.dll"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qcertonlybackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qcertonlybackend.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qopensslbackend.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qopensslbackend.dll"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qopensslbackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qopensslbackend.pdb"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qschannelbackend.dll" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qschannelbackend.dll"
    File /a "/oname=engines\colmap-cuda\plugins\tls\qschannelbackend.pdb" "A:\project\splat\src-tauri\..\engines\colmap-cuda\plugins\tls\qschannelbackend.pdb"
    File /a "/oname=engines\ffmpeg\README.md" "A:\project\splat\src-tauri\..\engines\ffmpeg\README.md"
    File /a "/oname=engines\ffmpeg\avcodec-62.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\avcodec-62.dll"
    File /a "/oname=engines\ffmpeg\avdevice-62.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\avdevice-62.dll"
    File /a "/oname=engines\ffmpeg\avfilter-11.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\avfilter-11.dll"
    File /a "/oname=engines\ffmpeg\avformat-62.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\avformat-62.dll"
    File /a "/oname=engines\ffmpeg\avutil-60.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\avutil-60.dll"
    File /a "/oname=engines\ffmpeg\ffmpeg.exe" "A:\project\splat\src-tauri\..\engines\ffmpeg\ffmpeg.exe"
    File /a "/oname=engines\ffmpeg\ffplay.exe" "A:\project\splat\src-tauri\..\engines\ffmpeg\ffplay.exe"
    File /a "/oname=engines\ffmpeg\ffprobe.exe" "A:\project\splat\src-tauri\..\engines\ffmpeg\ffprobe.exe"
    File /a "/oname=engines\ffmpeg\swresample-6.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\swresample-6.dll"
    File /a "/oname=engines\ffmpeg\swscale-9.dll" "A:\project\splat\src-tauri\..\engines\ffmpeg\swscale-9.dll"
    File /a "/oname=engines\manifest.json" "A:\project\splat\src-tauri\..\engines\manifest.json"
    File /a "/oname=licenses\Brush-LICENSE.txt" "A:\project\splat\src-tauri\..\licenses\Brush-LICENSE.txt"
    File /a "/oname=licenses\COLMAP-LICENSE.txt" "A:\project\splat\src-tauri\..\licenses\COLMAP-LICENSE.txt"
    File /a "/oname=licenses\FFmpeg-LGPL-2.1.txt" "A:\project\splat\src-tauri\..\licenses\FFmpeg-LGPL-2.1.txt"
    File /a "/oname=licenses\THIRD_PARTY_NOTICES.txt" "A:\project\splat\src-tauri\..\licenses\THIRD_PARTY_NOTICES.txt"

  ; Copy external binaries
    File /a "/oname=splatstudio.exe" "A:\project\splat\src-tauri\target\release\splatstudio.exe"

  ; Create file associations

  ; Register deep links

  ; Create uninstaller
  WriteUninstaller "$INSTDIR\uninstall.exe"

  ; Save $INSTDIR in registry for future installations
  WriteRegStr SHCTX "${MANUPRODUCTKEY}" "" $INSTDIR

  !if "${INSTALLMODE}" == "both"
    ; Save install mode to be selected by default for the next installation such as updating
    ; or when uninstalling
    WriteRegStr SHCTX "${UNINSTKEY}" $MultiUser.InstallMode 1
  !endif

  ; Remove old main binary if it doesn't match new main binary name
  ReadRegStr $OldMainBinaryName SHCTX "${UNINSTKEY}" "MainBinaryName"
  ${If} $OldMainBinaryName != ""
  ${AndIf} $OldMainBinaryName != "${MAINBINARYNAME}.exe"
    Delete "$INSTDIR\$OldMainBinaryName"
  ${EndIf}

  ; Save current MAINBINARYNAME for future updates
  WriteRegStr SHCTX "${UNINSTKEY}" "MainBinaryName" "${MAINBINARYNAME}.exe"

  ; Registry information for add/remove programs
  WriteRegStr SHCTX "${UNINSTKEY}" "DisplayName" "${PRODUCTNAME}"
  WriteRegStr SHCTX "${UNINSTKEY}" "DisplayIcon" "$\"$INSTDIR\${MAINBINARYNAME}.exe$\""
  WriteRegStr SHCTX "${UNINSTKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr SHCTX "${UNINSTKEY}" "Publisher" "${MANUFACTURER}"
  WriteRegStr SHCTX "${UNINSTKEY}" "InstallLocation" "$\"$INSTDIR$\""
  WriteRegStr SHCTX "${UNINSTKEY}" "UninstallString" "$\"$INSTDIR\uninstall.exe$\""
  WriteRegDWORD SHCTX "${UNINSTKEY}" "NoModify" "1"
  WriteRegDWORD SHCTX "${UNINSTKEY}" "NoRepair" "1"

  ${GetSize} "$INSTDIR" "/M=uninstall.exe /S=0K /G=0" $0 $1 $2
  IntOp $0 $0 + ${ESTIMATEDSIZE}
  IntFmt $0 "0x%08X" $0
  WriteRegDWORD SHCTX "${UNINSTKEY}" "EstimatedSize" "$0"

  !if "${HOMEPAGE}" != ""
    WriteRegStr SHCTX "${UNINSTKEY}" "URLInfoAbout" "${HOMEPAGE}"
    WriteRegStr SHCTX "${UNINSTKEY}" "URLUpdateInfo" "${HOMEPAGE}"
    WriteRegStr SHCTX "${UNINSTKEY}" "HelpLink" "${HOMEPAGE}"
  !endif

  ; Create start menu shortcut
  !insertmacro MUI_STARTMENU_WRITE_BEGIN Application
    Call CreateOrUpdateStartMenuShortcut
  !insertmacro MUI_STARTMENU_WRITE_END

  ; Create desktop shortcut for silent and passive installers
  ; because finish page will be skipped
  ${If} $PassiveMode = 1
  ${OrIf} ${Silent}
    Call CreateOrUpdateDesktopShortcut
  ${EndIf}

  !ifmacrodef NSIS_HOOK_POSTINSTALL
    !insertmacro NSIS_HOOK_POSTINSTALL
  !endif

  ; Auto close this page for passive mode
  ${If} $PassiveMode = 1
    SetAutoClose true
  ${EndIf}
SectionEnd

Function .onInstSuccess
  ; Check for `/R` flag only in silent and passive installers because
  ; GUI installer has a toggle for the user to (re)start the app
  ${If} $PassiveMode = 1
  ${OrIf} ${Silent}
    ${GetOptions} $CMDLINE "/R" $R0
    ${IfNot} ${Errors}
      ${GetOptions} $CMDLINE "/ARGS" $R0
      nsis_tauri_utils::RunAsUser "$INSTDIR\${MAINBINARYNAME}.exe" "$R0"
    ${EndIf}
  ${EndIf}
FunctionEnd

Function un.onInit
  !insertmacro SetContext

  !if "${INSTALLMODE}" == "both"
    !insertmacro MULTIUSER_UNINIT
  !endif

  !insertmacro MUI_UNGETLANGUAGE

  ${GetOptions} $CMDLINE "/P" $PassiveMode
  ${IfNot} ${Errors}
    StrCpy $PassiveMode 1
  ${EndIf}

  ${GetOptions} $CMDLINE "/UPDATE" $UpdateMode
  ${IfNot} ${Errors}
    StrCpy $UpdateMode 1
  ${EndIf}
FunctionEnd

Section Uninstall

  !ifmacrodef NSIS_HOOK_PREUNINSTALL
    !insertmacro NSIS_HOOK_PREUNINSTALL
  !endif

  !insertmacro CheckIfAppIsRunning "${MAINBINARYNAME}.exe" "${PRODUCTNAME}"

  ; Delete the app directory and its content from disk
  ; Copy main executable
  Delete "$INSTDIR\${MAINBINARYNAME}.exe"

  ; Delete resources
    Delete "$INSTDIR\GENERATED_OUTPUTS.md"
    Delete "$INSTDIR\LICENSE"
    Delete "$INSTDIR\NOTICE"
    Delete "$INSTDIR\TRADEMARK_POLICY.md"
    Delete "$INSTDIR\engines\brush\CHANGELOG.md"
    Delete "$INSTDIR\engines\brush\LICENSE"
    Delete "$INSTDIR\engines\brush\README.md"
    Delete "$INSTDIR\engines\brush\brush_app.exe"
    Delete "$INSTDIR\engines\colmap\COLMAP.bat"
    Delete "$INSTDIR\engines\colmap\README.md"
    Delete "$INSTDIR\engines\colmap\RUN_TESTS.bat"
    Delete "$INSTDIR\engines\colmap\bin\Iex-3_4.dll"
    Delete "$INSTDIR\engines\colmap\bin\IlmThread-3_4.dll"
    Delete "$INSTDIR\engines\colmap\bin\Imath-3_2.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenColorIO_2_5.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenEXR-3_4.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenEXRCore-3_4.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenEXRUtil-3_4.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenImageIO.dll"
    Delete "$INSTDIR\engines\colmap\bin\OpenImageIO_Util.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Concurrent.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Core.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6DBus.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Gui.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Network.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6OpenGL.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6OpenGLWidgets.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6PrintSupport.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Sql.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Svg.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6SvgWidgets.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Test.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Widgets.dll"
    Delete "$INSTDIR\engines\colmap\bin\Qt6Xml.dll"
    Delete "$INSTDIR\engines\colmap\bin\absolute_pose_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\affine_transform_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\alignment_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\aliked_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\amd.dll"
    Delete "$INSTDIR\engines\colmap\bin\automatic_reconstruction_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\base_controller_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\base_option_manager_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\bbox_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\bitmap_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\boost_atomic-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_chrono-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_container-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_date_time-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_filesystem-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_graph-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_iostreams-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_program_options-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_random-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_serialization-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_thread-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\boost_wserialization-vc143-mt-x64-1_90.dll"
    Delete "$INSTDIR\engines\colmap\bin\brotlicommon.dll"
    Delete "$INSTDIR\engines\colmap\bin\brotlidec.dll"
    Delete "$INSTDIR\engines\colmap\bin\brotlienc.dll"
    Delete "$INSTDIR\engines\colmap\bin\bundle_adjustment_ceres_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\bundle_adjustment_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\bz2.dll"
    Delete "$INSTDIR\engines\colmap\bin\cache_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\calibration_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\camd.dll"
    Delete "$INSTDIR\engines\colmap\bin\camera_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\ccolamd.dll"
    Delete "$INSTDIR\engines\colmap\bin\ceres.dll"
    Delete "$INSTDIR\engines\colmap\bin\cholmod.dll"
    Delete "$INSTDIR\engines\colmap\bin\colamd.dll"
    Delete "$INSTDIR\engines\colmap\bin\colmap.exe"
    Delete "$INSTDIR\engines\colmap\bin\combination_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\connected_components_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\consistency_graph_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\controller_thread_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\coordinate_frame_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\correspondence_graph_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\covariance_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\database_cache_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\database_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\dbus-1-3.dll"
    Delete "$INSTDIR\engines\colmap\bin\deflate.dll"
    Delete "$INSTDIR\engines\colmap\bin\depth_map_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\double-conversion.dll"
    Delete "$INSTDIR\engines\colmap\bin\eigen_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\endian_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\enum_utils_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\essential_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\extractor_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\feature_extraction_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\feature_matching_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\feature_matching_utils_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\file_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\fmt.dll"
    Delete "$INSTDIR\engines\colmap\bin\frame_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\freetype.dll"
    Delete "$INSTDIR\engines\colmap\bin\fundamental_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\fusion_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\generalized_absolute_pose_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\generalized_pose_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\generalized_relative_pose_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\geometry_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\gflags.dll"
    Delete "$INSTDIR\engines\colmap\bin\glew32.dll"
    Delete "$INSTDIR\engines\colmap\bin\global_mapper_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\global_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\global_positioning_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\glog.dll"
    Delete "$INSTDIR\engines\colmap\bin\gmock.dll"
    Delete "$INSTDIR\engines\colmap\bin\gmock_main.dll"
    Delete "$INSTDIR\engines\colmap\bin\gmp-10.dll"
    Delete "$INSTDIR\engines\colmap\bin\gmpxx-4.dll"
    Delete "$INSTDIR\engines\colmap\bin\gps_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\graph_cut_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\gravity_refinement_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\gtest.dll"
    Delete "$INSTDIR\engines\colmap\bin\gtest_main.dll"
    Delete "$INSTDIR\engines\colmap\bin\harfbuzz-subset.dll"
    Delete "$INSTDIR\engines\colmap\bin\harfbuzz.dll"
    Delete "$INSTDIR\engines\colmap\bin\hierarchical_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\homography_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\icudt78.dll"
    Delete "$INSTDIR\engines\colmap\bin\icuin78.dll"
    Delete "$INSTDIR\engines\colmap\bin\icuio78.dll"
    Delete "$INSTDIR\engines\colmap\bin\icutu78.dll"
    Delete "$INSTDIR\engines\colmap\bin\icuuc78.dll"
    Delete "$INSTDIR\engines\colmap\bin\image_reader_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\image_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\incremental_mapper_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\incremental_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\incremental_triangulator_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\index_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\inverted_file_entry_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\jasper.dll"
    Delete "$INSTDIR\engines\colmap\bin\jpeg62.dll"
    Delete "$INSTDIR\engines\colmap\bin\least_absolute_deviations_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\legacy.dll"
    Delete "$INSTDIR\engines\colmap\bin\libcrypto-3-x64.dll"
    Delete "$INSTDIR\engines\colmap\bin\libcurl.dll"
    Delete "$INSTDIR\engines\colmap\bin\libecpg.dll"
    Delete "$INSTDIR\engines\colmap\bin\libecpg_compat.dll"
    Delete "$INSTDIR\engines\colmap\bin\libexpat.dll"
    Delete "$INSTDIR\engines\colmap\bin\libgcc_s_seh-1.dll"
    Delete "$INSTDIR\engines\colmap\bin\libgfortran-5.dll"
    Delete "$INSTDIR\engines\colmap\bin\liblapack.dll"
    Delete "$INSTDIR\engines\colmap\bin\liblzma.dll"
    Delete "$INSTDIR\engines\colmap\bin\libpgtypes.dll"
    Delete "$INSTDIR\engines\colmap\bin\libpng16.dll"
    Delete "$INSTDIR\engines\colmap\bin\libpq.dll"
    Delete "$INSTDIR\engines\colmap\bin\libquadmath-0.dll"
    Delete "$INSTDIR\engines\colmap\bin\libssl-3-x64.dll"
    Delete "$INSTDIR\engines\colmap\bin\libwinpthread-1.dll"
    Delete "$INSTDIR\engines\colmap\bin\line_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\logging_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\loransac_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\lz4.dll"
    Delete "$INSTDIR\engines\colmap\bin\mat_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\matcher_cache_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\matcher_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\math_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\matrix_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\md4c-html.dll"
    Delete "$INSTDIR\engines\colmap\bin\md4c.dll"
    Delete "$INSTDIR\engines\colmap\bin\mesh_simplification_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\meshing_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\misc_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\model_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\models_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\motion_averaging_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\mpfr-6.dll"
    Delete "$INSTDIR\engines\colmap\bin\normal_map_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\normalization_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\observation_manager_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\onnx_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\onnxruntime.dll"
    Delete "$INSTDIR\engines\colmap\bin\onnxruntime_providers_shared.dll"
    Delete "$INSTDIR\engines\colmap\bin\openblas.dll"
    Delete "$INSTDIR\engines\colmap\bin\opengl_utils_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\openjph.0.26.dll"
    Delete "$INSTDIR\engines\colmap\bin\option_manager_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\pairing_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\pcre2-16.dll"
    Delete "$INSTDIR\engines\colmap\bin\pcre2-32.dll"
    Delete "$INSTDIR\engines\colmap\bin\pcre2-8.dll"
    Delete "$INSTDIR\engines\colmap\bin\pcre2-posix.dll"
    Delete "$INSTDIR\engines\colmap\bin\pkgconf-7.dll"
    Delete "$INSTDIR\engines\colmap\bin\ply_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\point2d_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\point3d_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\polynomial_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\pose_graph_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\pose_prior_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\pose_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\poselib_utils_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\progressive_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\projection_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\random_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\random_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\ransac_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_clustering_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_io_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_manager_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_pruning_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reconstruction_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\reprojection_error_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\rig_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\rigid3_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\rigid3_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\rotation_averaging_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\sampson_error_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\scene_clustering_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\sift_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\sim3_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\sim3_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\similarity_transform_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\spanning_tree_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\spqr.dll"
    Delete "$INSTDIR\engines\colmap\bin\sprt_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\sqlite3.dll"
    Delete "$INSTDIR\engines\colmap\bin\string_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\suitesparseconfig.dll"
    Delete "$INSTDIR\engines\colmap\bin\support_measurement_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\synthetic_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\texture_mapping_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\threading_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\tiff.dll"
    Delete "$INSTDIR\engines\colmap\bin\timer_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\track_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\translation_transform_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\triangulation_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\turbojpeg.dll"
    Delete "$INSTDIR\engines\colmap\bin\two_view_geometry_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\types_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\undistorters_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\undistortion_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\union_find_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\utils_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\version_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\view_graph_calibration_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\visibility_pyramid_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\visual_index_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\vote_and_verify_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\warp_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\workspace_test.exe"
    Delete "$INSTDIR\engines\colmap\bin\yaml-cpp.dll"
    Delete "$INSTDIR\engines\colmap\bin\zlib1.dll"
    Delete "$INSTDIR\engines\colmap\bin\zstd.dll"
    Delete "$INSTDIR\engines\colmap\plugins\generic\qtuiotouchplugin.dll"
    Delete "$INSTDIR\engines\colmap\plugins\generic\qtuiotouchplugin.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qgif.dll"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qgif.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qico.dll"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qico.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qjpeg.dll"
    Delete "$INSTDIR\engines\colmap\plugins\imageformats\qjpeg.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\networkinformation\qnetworklistmanager.dll"
    Delete "$INSTDIR\engines\colmap\plugins\networkinformation\qnetworklistmanager.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qdirect2d.dll"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qdirect2d.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qminimal.dll"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qminimal.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qoffscreen.dll"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qoffscreen.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qwindows.dll"
    Delete "$INSTDIR\engines\colmap\plugins\platforms\qwindows.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\sqldrivers\qsqlite.dll"
    Delete "$INSTDIR\engines\colmap\plugins\sqldrivers\qsqlite.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\sqldrivers\qsqlpsql.dll"
    Delete "$INSTDIR\engines\colmap\plugins\sqldrivers\qsqlpsql.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\styles\qmodernwindowsstyle.dll"
    Delete "$INSTDIR\engines\colmap\plugins\styles\qmodernwindowsstyle.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qcertonlybackend.dll"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qcertonlybackend.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qopensslbackend.dll"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qopensslbackend.pdb"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qschannelbackend.dll"
    Delete "$INSTDIR\engines\colmap\plugins\tls\qschannelbackend.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\COLMAP.bat"
    Delete "$INSTDIR\engines\colmap-cuda\RUN_TESTS.bat"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Iex-3_4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\IlmThread-3_4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Imath-3_2.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenColorIO_2_5.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenEXR-3_4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenEXRCore-3_4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenEXRUtil-3_4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenImageIO.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\OpenImageIO_Util.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Concurrent.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Core.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6DBus.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Gui.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Network.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6OpenGL.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6OpenGLWidgets.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6PrintSupport.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Sql.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Svg.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6SvgWidgets.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Test.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Widgets.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\Qt6Xml.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\absolute_pose_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\advancing_front_meshing_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\affine_transform_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\alignment_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\aliked_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\amd.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\automatic_reconstruction_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\base_controller_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\base_option_manager_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\bbox_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\bitmap_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_atomic-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_chrono-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_container-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_date_time-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_filesystem-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_graph-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_iostreams-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_program_options-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_random-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_serialization-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_thread-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\boost_wserialization-vc145-mt-x64-1_91.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\brotlicommon.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\brotlidec.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\brotlienc.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\bundle_adjustment_ceres_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\bundle_adjustment_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\bz2.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\cache_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\calibration_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\camd.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\camera_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\ccolamd.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\ceres.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\cholmod.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\colamd.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\colmap.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\combination_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\connected_components_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\consistency_graph_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\controller_thread_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\coordinate_frame_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\correspondence_graph_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\covariance_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\database_cache_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\database_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\dbus-1-3.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\deflate.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\delaunay_meshing_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\depth_map_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\double-conversion.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\eigen_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\endian_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\enum_utils_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\essential_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\extractor_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\feature_extraction_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\feature_matching_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\feature_matching_utils_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\file_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\fmt.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\frame_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\freetype.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\fundamental_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\fusion_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\generalized_absolute_pose_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\generalized_pose_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\generalized_relative_pose_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\geometry_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gflags.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\glew32.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\global_mapper_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\global_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\global_positioning_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\glog.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gmock.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gmock_main.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gmp-10.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gmpxx-4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gps_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gpu_mat_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\graph_cut_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gravity_refinement_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gtest.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\gtest_main.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\harfbuzz-gpu.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\harfbuzz-raster.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\harfbuzz-subset.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\harfbuzz-vector.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\harfbuzz.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\hierarchical_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\homography_matrix_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\icudt78.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\icuin78.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\icuio78.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\icutu78.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\icuuc78.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\image_reader_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\image_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\incremental_mapper_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\incremental_pipeline_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\incremental_triangulator_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\index_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\inverted_file_entry_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\jasper.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\jpeg62.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\least_absolute_deviations_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\legacy.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libcrypto-3-x64.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libcurl.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libecpg.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libecpg_compat.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libexpat.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libgcc_s_seh-1.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libgfortran-5.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\liblapack.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\liblzma.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libpgtypes.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libpng16.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libpq.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libquadmath-0.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libssl-3-x64.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\libwinpthread-1.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\line_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\logging_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\loransac_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\lz4.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\mat_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\matcher_cache_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\matcher_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\math_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\matrix_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\md4c-html.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\md4c.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\mesh_simplification_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\misc_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\model_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\models_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\motion_averaging_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\mpfr-6.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\normal_map_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\normalization_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\observation_manager_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\onnx_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\onnxruntime.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\onnxruntime_providers_cuda.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\onnxruntime_providers_shared.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\openblas.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\opengl_utils_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\openjph.0.28.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\option_manager_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pairing_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pcre2-16.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pcre2-32.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pcre2-8.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pcre2-posix.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\ply_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\point2d_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\point3d_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\poisson_meshing_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\polynomial_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pose_graph_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pose_prior_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\pose_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\poselib_utils_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\progressive_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\projection_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\random_sampler_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\random_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\ransac_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_clustering_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_io_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_manager_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_pruning_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reconstruction_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\reprojection_error_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\rig_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\rigid3_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\rigid3_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\rotation_averaging_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sampson_error_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\scene_clustering_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sift_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sim3_matchers_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sim3_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\similarity_transform_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\spanning_tree_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sparse_cholesky_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\spqr.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sprt_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\sqlite3.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\string_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\suitesparseconfig.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\support_measurement_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\synthetic_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\texture_mapping_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\threading_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\tiff.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\timer_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\track_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\translation_transform_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\triangulation_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\turbojpeg.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\two_view_geometry_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\types_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\undistorters_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\undistortion_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\union_find_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\utils_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\version_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\view_graph_calibration_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\visibility_pyramid_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\visual_index_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\vote_and_verify_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\warp_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\workspace_test.exe"
    Delete "$INSTDIR\engines\colmap-cuda\bin\yaml-cpp.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\z.dll"
    Delete "$INSTDIR\engines\colmap-cuda\bin\zstd.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\generic\qtuiotouchplugin.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\generic\qtuiotouchplugin.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\iconengines\qsvgicon.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\iconengines\qsvgicon.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qgif.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qgif.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qico.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qico.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qjpeg.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qjpeg.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qsvg.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\imageformats\qsvg.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\networkinformation\qnetworklistmanager.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qdirect2d.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qdirect2d.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qminimal.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qminimal.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qoffscreen.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qoffscreen.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qwindows.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\platforms\qwindows.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers\qsqlite.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers\qsqlite.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers\qsqlpsql.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\styles\qmodernwindowsstyle.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qcertonlybackend.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qcertonlybackend.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qopensslbackend.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qopensslbackend.pdb"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qschannelbackend.dll"
    Delete "$INSTDIR\engines\colmap-cuda\plugins\tls\qschannelbackend.pdb"
    Delete "$INSTDIR\engines\ffmpeg\README.md"
    Delete "$INSTDIR\engines\ffmpeg\avcodec-62.dll"
    Delete "$INSTDIR\engines\ffmpeg\avdevice-62.dll"
    Delete "$INSTDIR\engines\ffmpeg\avfilter-11.dll"
    Delete "$INSTDIR\engines\ffmpeg\avformat-62.dll"
    Delete "$INSTDIR\engines\ffmpeg\avutil-60.dll"
    Delete "$INSTDIR\engines\ffmpeg\ffmpeg.exe"
    Delete "$INSTDIR\engines\ffmpeg\ffplay.exe"
    Delete "$INSTDIR\engines\ffmpeg\ffprobe.exe"
    Delete "$INSTDIR\engines\ffmpeg\swresample-6.dll"
    Delete "$INSTDIR\engines\ffmpeg\swscale-9.dll"
    Delete "$INSTDIR\engines\manifest.json"
    Delete "$INSTDIR\licenses\Brush-LICENSE.txt"
    Delete "$INSTDIR\licenses\COLMAP-LICENSE.txt"
    Delete "$INSTDIR\licenses\FFmpeg-LGPL-2.1.txt"
    Delete "$INSTDIR\licenses\THIRD_PARTY_NOTICES.txt"

  ; Delete external binaries
    Delete "$INSTDIR\splatstudio.exe"

  ; Delete app associations

  ; Delete deep links


  ; Delete uninstaller
  Delete "$INSTDIR\uninstall.exe"

  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\generic"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\imageformats"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\networkinformation"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\platforms"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\sqldrivers"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\styles"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins\tls"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\generic"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\iconengines"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\imageformats"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\networkinformation"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\platforms"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\sqldrivers"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\styles"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins\tls"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\bin"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap\plugins"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\bin"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda\plugins"
  RMDir /REBOOTOK "$INSTDIR\engines\brush"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap"
  RMDir /REBOOTOK "$INSTDIR\engines\colmap-cuda"
  RMDir /REBOOTOK "$INSTDIR\engines\ffmpeg"
  RMDir /REBOOTOK "$INSTDIR\engines"
  RMDir /REBOOTOK "$INSTDIR\licenses"
  RMDir "$INSTDIR"

  ; Remove shortcuts if not updating
  ${If} $UpdateMode <> 1
    !insertmacro DeleteAppUserModelId

    ; Remove start menu shortcut
    !insertmacro MUI_STARTMENU_GETFOLDER Application $AppStartMenuFolder
    !insertmacro IsShortcutTarget "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    Pop $0
    ${If} $0 = 1
      !insertmacro UnpinShortcut "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk"
      Delete "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk"
      RMDir "$SMPROGRAMS\$AppStartMenuFolder"
    ${EndIf}
    !insertmacro IsShortcutTarget "$SMPROGRAMS\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    Pop $0
    ${If} $0 = 1
      !insertmacro UnpinShortcut "$SMPROGRAMS\${PRODUCTNAME}.lnk"
      Delete "$SMPROGRAMS\${PRODUCTNAME}.lnk"
    ${EndIf}

    ; Remove desktop shortcuts
    !insertmacro IsShortcutTarget "$DESKTOP\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    Pop $0
    ${If} $0 = 1
      !insertmacro UnpinShortcut "$DESKTOP\${PRODUCTNAME}.lnk"
      Delete "$DESKTOP\${PRODUCTNAME}.lnk"
    ${EndIf}
  ${EndIf}

  ; Remove registry information for add/remove programs
  !if "${INSTALLMODE}" == "both"
    DeleteRegKey SHCTX "${UNINSTKEY}"
  !else if "${INSTALLMODE}" == "perMachine"
    DeleteRegKey HKLM "${UNINSTKEY}"
  !else
    DeleteRegKey HKCU "${UNINSTKEY}"
  !endif

  ; Removes the Autostart entry for ${PRODUCTNAME} from the HKCU Run key if it exists.
  ; This ensures the program does not launch automatically after uninstallation if it exists.
  ; If it doesn't exist, it does nothing.
  ; We do this when not updating (to preserve the registry value on updates)
  ${If} $UpdateMode <> 1
    DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${PRODUCTNAME}"
  ${EndIf}

  ; Delete app data if the checkbox is selected
  ; and if not updating
  ${If} $DeleteAppDataCheckboxState = 1
  ${AndIf} $UpdateMode <> 1
    ; Clear the install location $INSTDIR from registry
    DeleteRegKey SHCTX "${MANUPRODUCTKEY}"
    DeleteRegKey /ifempty SHCTX "${MANUKEY}"

    ; Clear the install language from registry
    DeleteRegValue HKCU "${MANUPRODUCTKEY}" "Installer Language"
    DeleteRegKey /ifempty HKCU "${MANUPRODUCTKEY}"
    DeleteRegKey /ifempty HKCU "${MANUKEY}"

    SetShellVarContext current
    RmDir /r "$APPDATA\${BUNDLEID}"
    RmDir /r "$LOCALAPPDATA\${BUNDLEID}"
  ${EndIf}

  !ifmacrodef NSIS_HOOK_POSTUNINSTALL
    !insertmacro NSIS_HOOK_POSTUNINSTALL
  !endif

  ; Auto close if passive mode or updating
  ${If} $PassiveMode = 1
  ${OrIf} $UpdateMode = 1
    SetAutoClose true
  ${EndIf}
SectionEnd

Function RestorePreviousInstallLocation
  ReadRegStr $4 SHCTX "${MANUPRODUCTKEY}" ""
  StrCmp $4 "" +2 0
    StrCpy $INSTDIR $4
FunctionEnd

Function Skip
  Abort
FunctionEnd

Function SkipIfPassive
  ${IfThen} $PassiveMode = 1  ${|} Abort ${|}
FunctionEnd
Function un.SkipIfPassive
  ${IfThen} $PassiveMode = 1  ${|} Abort ${|}
FunctionEnd

Function CreateOrUpdateStartMenuShortcut
  ; We used to use product name as MAINBINARYNAME
  ; migrate old shortcuts to target the new MAINBINARYNAME
  StrCpy $R0 0

  !insertmacro IsShortcutTarget "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk" "$INSTDIR\$OldMainBinaryName"
  Pop $0
  ${If} $0 = 1
    !insertmacro SetShortcutTarget "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    StrCpy $R0 1
  ${EndIf}

  !insertmacro IsShortcutTarget "$SMPROGRAMS\${PRODUCTNAME}.lnk" "$INSTDIR\$OldMainBinaryName"
  Pop $0
  ${If} $0 = 1
    !insertmacro SetShortcutTarget "$SMPROGRAMS\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    StrCpy $R0 1
  ${EndIf}

  ${If} $R0 = 1
    Return
  ${EndIf}

  ; Skip creating shortcut if in update mode or no shortcut mode
  ; but always create if migrating from wix
  ${If} $WixMode = 0
    ${If} $UpdateMode = 1
    ${OrIf} $NoShortcutMode = 1
      Return
    ${EndIf}
  ${EndIf}

  !if "${STARTMENUFOLDER}" != ""
    CreateDirectory "$SMPROGRAMS\$AppStartMenuFolder"
    CreateShortcut "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    !insertmacro SetLnkAppUserModelId "$SMPROGRAMS\$AppStartMenuFolder\${PRODUCTNAME}.lnk"
  !else
    CreateShortcut "$SMPROGRAMS\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    !insertmacro SetLnkAppUserModelId "$SMPROGRAMS\${PRODUCTNAME}.lnk"
  !endif
FunctionEnd

Function CreateOrUpdateDesktopShortcut
  ; We used to use product name as MAINBINARYNAME
  ; migrate old shortcuts to target the new MAINBINARYNAME
  !insertmacro IsShortcutTarget "$DESKTOP\${PRODUCTNAME}.lnk" "$INSTDIR\$OldMainBinaryName"
  Pop $0
  ${If} $0 = 1
    !insertmacro SetShortcutTarget "$DESKTOP\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
    Return
  ${EndIf}

  ; Skip creating shortcut if in update mode or no shortcut mode
  ; but always create if migrating from wix
  ${If} $WixMode = 0
    ${If} $UpdateMode = 1
    ${OrIf} $NoShortcutMode = 1
      Return
    ${EndIf}
  ${EndIf}

  CreateShortcut "$DESKTOP\${PRODUCTNAME}.lnk" "$INSTDIR\${MAINBINARYNAME}.exe"
  !insertmacro SetLnkAppUserModelId "$DESKTOP\${PRODUCTNAME}.lnk"
FunctionEnd
