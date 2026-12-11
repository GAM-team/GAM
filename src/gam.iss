; --- 1. PREPROCESSOR DEFINITIONS ---
#define AppVersion GetEnv("GAMVERSION")
#if AppVersion == ""
  #define AppVersion "7.0.0" 
#endif

; Pull architecture directly from GitHub Actions environment variable
#define RunnerArch GetEnv("RUNNER_ARCH")

[Setup]
; --- 2. CORE APPLICATION INFO ---
AppId={{D86B52B2-EFE9-4F9D-8BA3-9D84B9B2D319}
AppName=GAM7
AppVersion={#AppVersion}
AppPublisher=GAM Team - google-apps-manager@googlegroups.com
; Program Files only lets administrators change the files, and this folder is on the system PATH
DefaultDirName={autopf}\GAM7
LicenseFile=dist\gam\gam7\LICENSE
PrivilegesRequired=admin
ChangesEnvironment=yes
SignedUninstaller=yes

; Tell Inno Setup to use a custom signtool defined via the command line
SignTool=gamsigntool

; --- 3. COMPRESSION & OPTIMIZATION ---
Compression=lzma2/ultra64
SolidCompression=yes

; --- 4. DYNAMIC ARCHITECTURE CONFIGURATION ---
; GitHub Actions RUNNER_ARCH is typically uppercase "ARM64" or "X64"
#if RunnerArch == "ARM64" || RunnerArch == "arm64"
  ArchitecturesAllowed=arm64
  ArchitecturesInstallIn64BitMode=arm64
  OutputBaseFilename=gam-{#AppVersion}-windows-arm64
#else
  ArchitecturesAllowed=x64compatible
  ArchitecturesInstallIn64BitMode=x64compatible
  OutputBaseFilename=gam-{#AppVersion}-windows-x86_64
#endif

[Messages]
; Custom error if an admin tries to run the ARM64 installer on an Intel machine
#if RunnerArch == "ARM64" || RunnerArch == "arm64"
WindowsVersionNotSupported=You downloaded the ARM64 version of GAM, but this computer has an Intel or AMD processor.%n%nPlease go back to the release page and download the x86_64 installer instead.
#endif

[Files]
; --- 5. DYNAMIC FILE INCLUSION ---
Source: "dist\gam\gam7\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
; --- 6. PATH ENVIRONMENT VARIABLE ---
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; \
    ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; \
    Check: NeedsAddPath(ExpandConstant('{app}'))

[Code]
const
  ERROR_SUCCESS = 0;

function MsiEnumRelatedProducts(lpUpgradeCode: string; dwReserved: Integer; iProductIndex: Integer; lpProductBuf: string): Integer;
  external 'MsiEnumRelatedProductsW@msi.dll stdcall';

function UninstallWixMSI(): Boolean;
var
  UpgradeCode: string;
  ProductCode: string;
  ResultCode: Integer;
begin
  UpgradeCode := '{D86B52B2-EFE9-4F9D-8BA3-9D84B9B2D319}';
  ProductCode := StringOfChar(' ', 39); 
  
  ResultCode := MsiEnumRelatedProducts(UpgradeCode, 0, 0, ProductCode);
  
  if ResultCode = ERROR_SUCCESS then
  begin
    ProductCode := Trim(ProductCode);
    Exec('msiexec.exe', '/x ' + ProductCode + ' /qn /norestart', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  end;
  
  Result := True;
end;

function InitializeSetup(): Boolean;
begin
  // --- Architecture Warning for Emulation ---
  #if RunnerArch != "ARM64" && RunnerArch != "arm64"
  if IsArm64() then
  begin
    if MsgBox('Notice: You are installing the Intel (x86_64) build of GAM on an ARM processor.' + #13#10#13#10 +
              'While this will work via Windows emulation, it will perform worse than the native ARM64 version.' + #13#10#13#10 +
              'Do you want to continue with the installation anyway?', 
              mbConfirmation, MB_YESNO) = idNo then
    begin
      Result := False; 
      Exit;
    end;
  end;
  #endif

  UninstallWixMSI();
  Result := True; 
end;

function NeedsAddPath(Param: string): boolean;
var
  OrigPath: string;
begin
  if not RegQueryStringValue(HKEY_LOCAL_MACHINE,
    'SYSTEM\CurrentControlSet\Control\Session Manager\Environment',
    'Path', OrigPath)
  then begin
    Result := True;
    exit;
  end;
  Result := Pos(';' + Param + ';', ';' + OrigPath + ';') = 0;
end;

// --- 7. MOVE AN OLD {sd}\GAM7 INSTALL TO THE NEW DEFAULT FOLDER ---
// Earlier installers used {sd}\GAM7 (normally C:\GAM7). A folder in the drive root lets ordinary users change
// the files in it, and it is on the system PATH. An upgrade of an install in that folder moves GAM to the new
// default folder: the old program files are uninstalled and the old PATH entry is removed. Files that were
// not installed by GAM (your own scripts, CSV files) are left where they are.
// To keep GAM in the old folder run the installer with /DIR="C:\GAM7".
const
  UNINSTALL_KEY = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{D86B52B2-EFE9-4F9D-8BA3-9D84B9B2D319}_is1';
  ENVIRONMENT_KEY = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment';

function PreviousInstallDir(): String;
begin
  if not RegQueryStringValue(HKEY_LOCAL_MACHINE, UNINSTALL_KEY, 'Inno Setup: App Path', Result) then
    Result := ''
  else
    Result := RemoveBackslashUnlessRoot(Trim(Result));
end;

function IsOldDefaultDir(Dir: String): Boolean;
begin
  Result := (Dir <> '') and (CompareText(Dir, ExpandConstant('{sd}\GAM7')) = 0);
end;

procedure InitializeWizard();
begin
  // A folder given on the command line with /DIR= is used as it is
  if (ExpandConstant('{param:DIR|}') = '') and IsOldDefaultDir(PreviousInstallDir()) then
    WizardForm.DirEdit.Text := ExpandConstant('{autopf}\GAM7');
end;

procedure RemovePathEntry(Dir: String);
var
  OrigPath, Rest, Item, NewPath: String;
  P: Integer;
  Found: Boolean;
begin
  if not RegQueryStringValue(HKEY_LOCAL_MACHINE, ENVIRONMENT_KEY, 'Path', OrigPath) then
    Exit;
  Rest := OrigPath;
  NewPath := '';
  Found := False;
  while Rest <> '' do
  begin
    P := Pos(';', Rest);
    if P = 0 then
    begin
      Item := Rest;
      Rest := '';
    end
    else
    begin
      Item := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, Length(Rest));
    end;
    if CompareText(RemoveBackslashUnlessRoot(Trim(Item)), Dir) = 0 then
      Found := True
    else
    begin
      if NewPath <> '' then
        NewPath := NewPath + ';';
      NewPath := NewPath + Item;
    end;
  end;
  if Found then
  begin
    Log('Removing ' + Dir + ' from the system PATH');
    RegWriteExpandStringValue(HKEY_LOCAL_MACHINE, ENVIRONMENT_KEY, 'Path', NewPath);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  OldDir, NewDir: String;
  Code: Integer;
begin
  Result := '';
  OldDir := PreviousInstallDir();
  NewDir := RemoveBackslashUnlessRoot(WizardDirValue());
  if IsOldDefaultDir(OldDir) and (CompareText(OldDir, NewDir) <> 0) then
  begin
    Log('Moving GAM from ' + OldDir + ' to ' + NewDir);
    // Uninstall first: both folders use one uninstall entry, which the new install writes afterwards
    if FileExists(OldDir + '\unins000.exe') then
    begin
      if not Exec(OldDir + '\unins000.exe', '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART', '', SW_HIDE, ewWaitUntilTerminated, Code)
         or (Code <> 0) then
      begin
        Result := 'The old GAM in ' + OldDir + ' could not be removed. Close any program using it and run this installer again, ' +
                  'or run it with /DIR="' + OldDir + '" to keep GAM there.';
        Exit;
      end;
    end;
    RemovePathEntry(OldDir);
  end;
end;
