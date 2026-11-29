; ==============================================================================
; Doda Media Player Modern Windows Installer Script (NSIS 3.x)
; ==============================================================================

Unicode true

!define PRODUCT_NAME "Doda Media Player"
!define PRODUCT_VERSION "2.0.2"
!define PRODUCT_PUBLISHER "DodaTech"
!define PRODUCT_WEB_SITE "https://dodatech.com/software/dodamediaplayer/"
!define PRODUCT_APP_PATHS_KEY "Software\Microsoft\Windows\CurrentVersion\App Paths\doda-player.exe"
!define PRODUCT_DIR_REGKEY "Software\DodaTech\DodaMediaPlayer"
!define PRODUCT_UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT_NAME}"
!define PRODUCT_UNINST_ROOT_KEY "HKCU"

SetCompressor /SOLID lzma

; Modern UI 2
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"

; General Settings
Name "${PRODUCT_NAME} ${PRODUCT_VERSION}"
Caption "${PRODUCT_NAME} Setup"
OutFile "..\..\..\dodamediaplayer\releases\windows\DodaMediaPlayer-Setup-v2.0.2.exe"
InstallDir "$LOCALAPPDATA\Programs\${PRODUCT_NAME}"
InstallDirRegKey ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_DIR_REGKEY}" "InstallDir"
RequestExecutionLevel user

; Custom Icons
!define MUI_ICON "icon.ico"
!define MUI_UNICON "icon.ico"

; Custom Branding Images
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_BITMAP "installer_header.bmp"
!define MUI_HEADERIMAGE_UNBITMAP "installer_header.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP "installer_wizard.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "installer_wizard.bmp"

; Interface Settings
!define MUI_ABORTWARNING
BrandingText "DodaTech - High-Performance Multimedia"

; Wizard Pages
!define MUI_WELCOMEPAGE_TITLE "Welcome to Doda Media Player v2.0.2 Setup"
!define MUI_WELCOMEPAGE_TEXT "This wizard will guide you through the installation of Doda Media Player.$\r$\n$\r$\nFeatures included:$\r$\n  * Universal 200+ Format Support (Video, Audio, Playlists & Subtitles)$\r$\n  * Hardware-accelerated 4K/60fps Video Playback$\r$\n  * 10-Band Studio Graphic Equalizer$\r$\n  * 35,000+ Global Live Internet Radio Stations$\r$\n  * IPTV Live Streaming Support$\r$\n  * Dynamic Audio Spectrum Visualizers$\r$\n  * Millisecond Subtitle Synchronization$\r$\n$\r$\nClick Next to continue."
!insertmacro MUI_PAGE_WELCOME
!define MUI_COMPONENTSPAGE_SMALLDESC
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES

; Finish Page
!define MUI_FINISHPAGE_RUN "$INSTDIR\doda-player.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch Doda Media Player now"
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Open Windows Default Apps"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION OpenWindowsDefaultApps
!insertmacro MUI_PAGE_FINISH

Function OpenWindowsDefaultApps
  ExecShell "open" "ms-settings:defaultapps?registeredAppUser=Doda%20Media%20Player"
FunctionEnd

; Uninstaller Pages
!insertmacro MUI_UNPAGE_WELCOME
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH

; Languages
!insertmacro MUI_LANGUAGE "English"

; -----------------------------------------------------------------------------
; File Association Macros (matches src/core/associations.py HKCU schema)
; -----------------------------------------------------------------------------
!macro RegisterExt EXT UPPER_EXT
  WriteRegStr HKCU "Software\Classes\DodaMediaPlayer.AssocFile.${EXT}" "" "Doda Media Player ${UPPER_EXT} File"
  WriteRegStr HKCU "Software\Classes\DodaMediaPlayer.AssocFile.${EXT}\DefaultIcon" "" '"$INSTDIR\doda-player.exe",0'
  WriteRegStr HKCU "Software\Classes\DodaMediaPlayer.AssocFile.${EXT}\shell\open\command" "" '"$INSTDIR\doda-player.exe" "%1"'
  WriteRegStr HKCU "Software\Classes\.${EXT}\OpenWithProgids" "DodaMediaPlayer.AssocFile.${EXT}" ""
  WriteRegStr HKCU "Software\Classes\Applications\doda-player.exe\SupportedTypes" ".${EXT}" ""
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\FileAssociations" ".${EXT}" "DodaMediaPlayer.AssocFile.${EXT}"
!macroend

!macro UnregisterExt EXT
  ReadRegStr $0 HKCU "Software\Classes\.${EXT}" ""
  ${If} $0 == "DodaMediaPlayer.AssocFile.${EXT}"
    WriteRegStr HKCU "Software\Classes\.${EXT}" "" ""
  ${EndIf}
  DeleteRegValue HKCU "Software\Classes\.${EXT}\OpenWithProgids" "DodaMediaPlayer.AssocFile.${EXT}"
  DeleteRegValue HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\FileAssociations" ".${EXT}"
  DeleteRegKey HKCU "Software\Classes\DodaMediaPlayer.AssocFile.${EXT}"
!macroend

; -----------------------------------------------------------------------------
; Installer Sections
; -----------------------------------------------------------------------------
Function .onInit
  ; Close any running instance of Doda Media Player before installing or upgrading
  nsExec::ExecToStack 'taskkill /F /IM doda-player.exe'
  Pop $0
  Pop $1
  Sleep 500
FunctionEnd

Section "Doda Media Player (Required)" SEC_CORE
  SectionIn RO
  SetOutPath "$INSTDIR"
  SetOverwrite try

  ; Copy all built application files from dist/doda-player
  File /r "..\..\..\dist\doda-player\*"

  ; Write installation path to registry
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_DIR_REGKEY}" "InstallDir" "$INSTDIR"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_APP_PATHS_KEY}" "" "$INSTDIR\doda-player.exe"
  WriteRegStr HKCU "Software\Classes\Applications\doda-player.exe" "FriendlyAppName" "Doda Media Player"
  WriteRegStr HKCU "Software\Classes\Applications\doda-player.exe\DefaultIcon" "" '"$INSTDIR\doda-player.exe",0'
  WriteRegStr HKCU "Software\Classes\Applications\doda-player.exe\shell\open\command" "" '"$INSTDIR\doda-player.exe" "%1"'

  ; Register in Windows Default Apps (RegisteredApplications)
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities" "ApplicationName" "Doda Media Player"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities" "ApplicationDescription" "Modern 4K media player with 207+ formats, Live Radio, IPTV, and YouTube streaming."
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities" "ApplicationIcon" '"$INSTDIR\doda-player.exe",0'
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "audio/mpeg" "DodaMediaPlayer.AssocFile.mp3"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "audio/flac" "DodaMediaPlayer.AssocFile.flac"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "audio/wav" "DodaMediaPlayer.AssocFile.wav"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "video/mp4" "DodaMediaPlayer.AssocFile.mp4"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "video/x-matroska" "DodaMediaPlayer.AssocFile.mkv"
  WriteRegStr HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities\MIMEAssociations" "video/x-msvideo" "DodaMediaPlayer.AssocFile.avi"
  WriteRegStr HKCU "Software\RegisteredApplications" "Doda Media Player" "Software\DodaTech\DodaMediaPlayer\Capabilities"

  ; Create Start Menu Shortcuts
  CreateDirectory "$SMPROGRAMS\${PRODUCT_NAME}"
  CreateShortcut "$SMPROGRAMS\${PRODUCT_NAME}\${PRODUCT_NAME}.lnk" "$INSTDIR\doda-player.exe" "" "$INSTDIR\doda-player.exe" 0
  CreateShortcut "$SMPROGRAMS\${PRODUCT_NAME}\Uninstall ${PRODUCT_NAME}.lnk" "$INSTDIR\uninstall.exe" "" "$INSTDIR\uninstall.exe" 0

  ; Create Uninstaller
  WriteUninstaller "$INSTDIR\uninstall.exe"

  ; Add to Windows Add/Remove Programs
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "DisplayName" "${PRODUCT_NAME}"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "DisplayVersion" "${PRODUCT_VERSION}"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "Publisher" "${PRODUCT_PUBLISHER}"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "URLInfoAbout" "${PRODUCT_WEB_SITE}"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "DisplayIcon" "$INSTDIR\doda-player.exe,0"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "UninstallString" "$INSTDIR\uninstall.exe"
  WriteRegStr ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegDWORD ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "NoModify" 1
  WriteRegDWORD ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}" "NoRepair" 1
SectionEnd

Section "Desktop Shortcut" SEC_DESKTOP
  CreateShortcut "$DESKTOP\${PRODUCT_NAME}.lnk" "$INSTDIR\doda-player.exe" "" "$INSTDIR\doda-player.exe" 0
SectionEnd

SectionGroup /e "File Associations" SEC_ASSOC_GRP
  Section "Video Files (.mp4, .mkv, .avi, .mov, .webm, .wmv)" SEC_ASSOC_VIDEO
    !insertmacro RegisterExt "mp4" "MP4"
    !insertmacro RegisterExt "mkv" "MKV"
    !insertmacro RegisterExt "avi" "AVI"
    !insertmacro RegisterExt "mov" "MOV"
    !insertmacro RegisterExt "wmv" "WMV"
    !insertmacro RegisterExt "webm" "WEBM"
    !insertmacro RegisterExt "flv" "FLV"
    !insertmacro RegisterExt "m4v" "M4V"
    !insertmacro RegisterExt "ts" "TS"
  SectionEnd

  Section "Audio Files (.mp3, .flac, .wav, .aac, .m4a, .ogg, .opus)" SEC_ASSOC_AUDIO
    !insertmacro RegisterExt "mp3" "MP3"
    !insertmacro RegisterExt "flac" "FLAC"
    !insertmacro RegisterExt "wav" "WAV"
    !insertmacro RegisterExt "aac" "AAC"
    !insertmacro RegisterExt "m4a" "M4A"
    !insertmacro RegisterExt "ogg" "OGG"
    !insertmacro RegisterExt "opus" "OPUS"
    !insertmacro RegisterExt "wma" "WMA"
  SectionEnd

  Section "Playlist Files (.m3u, .m3u8, .pls, .xspf)" SEC_ASSOC_PLAYLIST
    !insertmacro RegisterExt "m3u" "M3U"
    !insertmacro RegisterExt "m3u8" "M3U8"
    !insertmacro RegisterExt "pls" "PLS"
    !insertmacro RegisterExt "xspf" "XSPF"
  SectionEnd
SectionGroupEnd

Section -RefreshShell
  System::Call 'shell32.dll::SHChangeNotify(i 0x08000000, i 0x0000, p 0, p 0)'
SectionEnd

; Component Descriptions
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_CORE} "Core Doda Media Player v${PRODUCT_VERSION} application files and Start Menu shortcuts."
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_DESKTOP} "Create a Doda Media Player shortcut on your Desktop."
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_ASSOC_GRP} "Register common media file extensions with Doda Media Player (200+ more available in Settings)."
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_ASSOC_VIDEO} "Associate common video formats (.mp4, .mkv, .avi, .mov, .wmv, .webm, .flv, .m4v, .ts)."
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_ASSOC_AUDIO} "Associate common audio formats (.mp3, .flac, .wav, .aac, .m4a, .ogg, .opus, .wma)."
  !insertmacro MUI_DESCRIPTION_TEXT ${SEC_ASSOC_PLAYLIST} "Associate common playlist formats (.m3u, .m3u8, .pls, .xspf)."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

; -----------------------------------------------------------------------------
; Uninstaller Section
; -----------------------------------------------------------------------------
Section "Uninstall"
  ; Remove Desktop Shortcut
  Delete "$DESKTOP\${PRODUCT_NAME}.lnk"

  ; Remove Start Menu Shortcuts
  Delete "$SMPROGRAMS\${PRODUCT_NAME}\${PRODUCT_NAME}.lnk"
  Delete "$SMPROGRAMS\${PRODUCT_NAME}\Uninstall ${PRODUCT_NAME}.lnk"
  RMDir "$SMPROGRAMS\${PRODUCT_NAME}"

  ; Clean up File Associations
  !insertmacro UnregisterExt "mp4"
  !insertmacro UnregisterExt "mkv"
  !insertmacro UnregisterExt "avi"
  !insertmacro UnregisterExt "mov"
  !insertmacro UnregisterExt "wmv"
  !insertmacro UnregisterExt "webm"
  !insertmacro UnregisterExt "flv"
  !insertmacro UnregisterExt "m4v"
  !insertmacro UnregisterExt "ts"
  !insertmacro UnregisterExt "mp3"
  !insertmacro UnregisterExt "flac"
  !insertmacro UnregisterExt "wav"
  !insertmacro UnregisterExt "aac"
  !insertmacro UnregisterExt "m4a"
  !insertmacro UnregisterExt "ogg"
  !insertmacro UnregisterExt "opus"
  !insertmacro UnregisterExt "wma"
  !insertmacro UnregisterExt "m3u"
  !insertmacro UnregisterExt "m3u8"
  !insertmacro UnregisterExt "pls"
  !insertmacro UnregisterExt "xspf"
  DeleteRegKey HKCU "Software\Classes\Applications\doda-player.exe"
  DeleteRegValue HKCU "Software\RegisteredApplications" "Doda Media Player"
  DeleteRegKey HKCU "Software\DodaTech\DodaMediaPlayer\Capabilities"

  ; Remove all installed files and directories
  RMDir /r "$INSTDIR"

  ; Remove Registry Keys
  DeleteRegKey ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_UNINST_KEY}"
  DeleteRegKey ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_DIR_REGKEY}"
  DeleteRegKey ${PRODUCT_UNINST_ROOT_KEY} "${PRODUCT_APP_PATHS_KEY}"

  System::Call 'shell32.dll::SHChangeNotify(i 0x08000000, i 0x0000, p 0, p 0)'

  SetAutoClose true
SectionEnd
