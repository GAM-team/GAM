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
; All users: Program Files (only administrators can change the files; the folder is on the system PATH)
; Just me: {autopf} is %LOCALAPPDATA%\Programs, and the folder goes on the user PATH
DefaultDirName={autopf}\GAM7
LicenseFile=dist\gam\gam7\LICENSE
; Install for all users by default, but let the person choose "just me".
; Command line: /ALLUSERS or /CURRENTUSER. A first-time silent install needs one of these
; (or /SUPPRESSMSGBOXES), otherwise Setup stops to ask. Upgrades reuse the earlier choice.
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog commandline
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
; HKA is HKLM for an all-users install and HKCU for a current-user install
Root: HKA; Subkey: "{code:EnvironmentKey}"; \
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

function EnvironmentKey(Param: string): string;
begin
  if IsAdminInstallMode() then
    Result := 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
  else
    Result := 'Environment';
end;

// The system Path is searched before the user Path, so an all-users copy hides a current-user copy
procedure WarnIfAllUsersInstallExists();
var
  Msg: string;
begin
  if not RegKeyExists(HKEY_LOCAL_MACHINE,
    'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{D86B52B2-EFE9-4F9D-8BA3-9D84B9B2D319}_is1') then
    exit;
  Msg := 'GAM7 is also installed for all users on this computer. Typing "gam" will keep running that copy ' +
         'until an administrator uninstalls it.';
  Log(Msg);
  if not WizardSilent() then
    SuppressibleMsgBox(Msg, mbInformation, MB_OK, IDOK);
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

  // Removing the old all-users MSI needs administrator rights
  if IsAdminInstallMode() then
    UninstallWixMSI()
  else
    WarnIfAllUsersInstallExists();
  Result := True; 
end;

function NeedsAddPath(Param: string): boolean;
var
  OrigPath: string;
begin
  if not RegQueryStringValue(HKA, EnvironmentKey(''), 'Path', OrigPath)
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
// not installed by GAM (your own scripts, CSV files, GAMWork, GAMConfig) are handled by section 8 below.
// To keep GAM in the old folder run the installer with /DIR="C:\GAM7".
const
  UNINSTALL_KEY = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{D86B52B2-EFE9-4F9D-8BA3-9D84B9B2D319}_is1';
  ENVIRONMENT_KEY = 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment';

function IsOldDefaultDir(Dir: String): Boolean;
begin
  Result := (Dir <> '') and (CompareText(Dir, ExpandConstant('{sd}\GAM7')) = 0);
end;

var
  FoundOldDir: String;
  SearchedOldDir: Boolean;

// A folder GAM can be moved out of: not a drive root, not under Program Files or Windows
function IsMovableDir(Dir: String): Boolean;
var
  D: String;
begin
  D := Lowercase(AddBackslash(Dir));
  Result := (Length(Dir) > 3) and (Pos(Lowercase(AddBackslash(ExpandConstant('{commonpf32}'))), D) <> 1) and
            (Pos(Lowercase(AddBackslash(ExpandConstant('{commonpf}'))), D) <> 1) and
            (Pos(Lowercase(AddBackslash(ExpandConstant('{win}'))), D) <> 1);
end;

// The first folder on the system Path that holds gam.exe and is named after GAM (a zip or copied install)
function GamDirOnPath(): String;
var
  Rest, Item: String;
  P: Integer;
begin
  Result := '';
  if not RegQueryStringValue(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment', 'Path', Rest) then
    Exit;
  while (Rest <> '') and (Result = '') do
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
    Item := RemoveBackslashUnlessRoot(Trim(Item));
    if CompareText(ExtractFileName(Item), 'gam.exe') = 0 then
      Item := ExtractFileDir(Item);
    // Only a folder named after GAM, because moving or locking a shared tools folder would break other things
    if (Item <> '') and (Pos('gam', Lowercase(ExtractFileName(Item))) > 0) and IsMovableDir(Item) and
       FileExists(Item + '\gam.exe') then
      Result := Item;
  end;
end;

// Where gam.exe is now ('' when there is none to move). Worked out once, before anything is uninstalled.
function PreviousInstallDir(): String;
var
  Dir: String;
begin
  if not SearchedOldDir then
  begin
    SearchedOldDir := True;
    FoundOldDir := '';
    // Only an all-users install may move or remove an existing all-users GAM
    if IsAdminInstallMode() then
    begin
      if RegQueryStringValue(HKEY_LOCAL_MACHINE, UNINSTALL_KEY, 'Inno Setup: App Path', Dir) then
      begin
        Dir := RemoveBackslashUnlessRoot(Trim(Dir));
        if IsMovableDir(Dir) and DirExists(Dir) then
          FoundOldDir := Dir;
      end;
      if FoundOldDir = '' then
        FoundOldDir := GamDirOnPath();
      if (FoundOldDir = '') and FileExists(ExpandConstant('{sd}\GAM7\gam.exe')) then
        FoundOldDir := ExpandConstant('{sd}\GAM7');
    end;
  end;
  Result := FoundOldDir;
end;

function IsOldDir(Dir: String): Boolean;
begin
  Result := (Dir <> '') and (CompareText(Dir, PreviousInstallDir()) = 0);
end;

// A zip or copied install has no uninstaller, so its program files are removed after the new GAM is installed
procedure RemoveOldProgramFiles(Dir: String);
begin
  DeleteFile(Dir + '\gam.exe');
  DelTree(Dir + '\lib', True, True, True);
  DeleteFile(Dir + '\LICENSE');
  DeleteFile(Dir + '\GamCommands.txt');
  DeleteFile(Dir + '\GamUpdate.txt');
  DeleteFile(Dir + '\cacerts.pem');
  DeleteFile(Dir + '\gam-setup.bat');
end;

// --- 8. FILES YOU KEEP IN THE OLD FOLDER ---
// Many people keep their own files in the old GAM folder: a GAMWork or GAMConfig folder, oauth2.txt,
// oauth2service.json, gam.cfg, batch files, CSV files. The old uninstaller removes only the files the installer put
// there, so everything else is still in the old folder after the old GAM is gone. When there is something left, the
// installer lists it and lets the user choose, item by item:
//   Stay where it is (the default) - nothing is touched, so nothing can break.
//   Move to the ProgramData folder - a folder for data shared by every user of the computer.
//   Move to the personal folder - a folder in the profile of the person running setup.
// Items that move are copied, then deleted from the old folder, and GAMCFGDIR and the paths inside gam.cfg (where
// GAMWork, GAMConfig and the other folders are named) are changed to follow each item to its new place.
// A silent install leaves the files alone unless it is given /OLDFILES=PROGRAMDATA (everything to the ProgramData
// folder) or /OLDFILES=MOVE /OLDFILESDIR="<folder>" (everything to that folder). /OLDFILESPLAN="GAMConfig=personal;
// GAMWork=programdata;notes.txt=stay" decides item by item (stay, programdata or personal; items not named get the
// /OLDFILES choice; personal needs /OLDFILESDIR).
const
  CFGDIR_VARIABLE = 'GAMCFGDIR';

var
  DataPage: TWizardPage;
  SummaryPage: TWizardPage;
  ItemsLabel: TNewStaticText;
  ItemsList: TNewListBox;
  DestLabel: TNewStaticText;
  DestCombo: TNewComboBox;
  ApplyAllButton: TNewButton;
  PDLabel: TNewStaticText;
  PDEdit: TNewEdit;
  PDBrowse: TNewButton;
  PersonalLabel: TNewStaticText;
  PersonalEdit: TNewEdit;
  PersonalBrowse: TNewButton;
  SummaryMemo: TNewMemo;
  ChoiceNames: TStringList;   // what the user decided, item by item: the item names ...
  ChoiceCodes: TStringList;   // ... and, in the same order, the code of the decision
  ShownNames: TStringList;    // the items listed on the page now
  ShownCodes: TStringList;    // and their codes, in the same order
  WizardChoices: Boolean;     // True once the user has been through the choice page
  SilentCode: Integer;        // the decision for every item when it comes from the command line
  PDDir: String;              // the ProgramData folder
  PersonalDir: String;        // the personal folder
  OldInstallDir: String;      // the old folder, kept from before the old GAM is uninstalled

// The codes: 0 = stay where it is, 1 = move to the ProgramData folder, 2 = move to the personal folder

// True when Name was put there by the installer
function IsInstalledItem(Name: String): Boolean;
var
  L: String;
begin
  L := Lowercase(Name);
  Result := (L = 'gam.exe') or (L = 'lib') or (L = 'license') or (L = 'gamcommands.txt') or (L = 'gamupdate.txt') or
            (L = 'cacerts.pem') or (L = 'gam-setup.bat') or (Copy(L, 1, 5) = 'unins');
end;

// True when Name is one of the files GAM keeps its sign-in and settings in
function IsCredentialFile(Name: String): Boolean;
var
  L: String;
begin
  L := Lowercase(Name);
  Result := (L = 'oauth2.txt') or (L = 'oauth2service.json') or (L = 'client_secrets.json');
end;

// Everything the installer did not put there is one of the user's own files and is listed
function IsProgramItem(Name: String): Boolean;
begin
  Result := IsInstalledItem(Name);
end;

// Put the names of everything in Dir that is not part of GAM itself into List
procedure ListOldItems(Dir: String; List: TStringList);
var
  FindRec: TFindRec;
begin
  List.Clear;
  if FindFirst(Dir + '\*', FindRec) then
  begin
    try
      repeat
        if (FindRec.Name <> '.') and (FindRec.Name <> '..') and (not IsProgramItem(FindRec.Name)) then
          List.Add(FindRec.Name);
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

// True when Path is Dir or a folder or file below it (compared without regard to upper and lower case)
function IsInsideDir(Path, Dir: String): Boolean;
var
  P, D: String;
begin
  P := Lowercase(AddBackslash(RemoveBackslashUnlessRoot(Path)));
  D := Lowercase(AddBackslash(RemoveBackslashUnlessRoot(Dir)));
  Result := Copy(P, 1, Length(D)) = D;
end;

// gam.cfg directly in the old folder never moves: GAM finds it through GAMCFGDIR, and GAM saves changes to it, so it
// stays where it is. Only the paths inside it are changed.
function IsPinnedItem(Name: String): Boolean;
begin
  Result := Lowercase(Name) = 'gam.cfg';
end;

// The decision for one item: from the wizard page when it was used, otherwise from the command line
function CodeOfItem(Name: String): Integer;
var
  I: Integer;
begin
  // An item that was not decided (a silent install, or an item that is new) gets the command line default
  Result := SilentCode;
  if IsPinnedItem(Name) then
  begin
    Result := 0;
    Exit;
  end;
  I := ChoiceNames.IndexOf(Name);
  if I >= 0 then
    Result := StrToIntDef(ChoiceCodes[I], 0);
end;

// The folder a code stands for ('' for stay)
function FolderOfCode(Code: Integer): String;
begin
  Result := '';
  if Code = 1 then
    Result := PDDir
  else if Code = 2 then
    Result := PersonalDir;
end;

function CodeText(Code: Integer): String;
begin
  if Code = 1 then
    Result := 'move to the ProgramData folder'
  else if Code = 2 then
    Result := 'move to your LocalAppData folder'
  else
    Result := 'stay where it is';
end;

// True when there is an old install in the old default folder, GAM is going to a different folder
// and the old folder holds files that are not part of GAM
function NeedDataChoice(): Boolean;
var
  OldDir: String;
  Items: TStringList;
begin
  Result := False;
  OldDir := PreviousInstallDir();
  if OldDir = '' then
    Exit;
  if CompareText(OldDir, RemoveBackslashUnlessRoot(WizardDirValue())) = 0 then
    Exit;
  Items := TStringList.Create;
  try
    ListOldItems(OldDir, Items);
    Result := Items.Count > 0;
  finally
    Items.Free;
  end;
end;

// Returns what is wrong with a folder chosen for moved files, or '' when it is acceptable
function DataDirProblem(Dir, OldDir, NewDir: String): String;
begin
  Result := '';
  if (Length(Dir) < 4) or (Copy(Dir, 2, 2) <> ':\') or (Pos('"', Dir) > 0) then
    Result := 'Enter the full path of a folder on a local drive, for example D:\GAMData. The top of a drive and network paths are not allowed. Folder: ' + Dir
  else if IsInsideDir(Dir, OldDir) then
    Result := 'The folder cannot be inside the old GAM folder (' + OldDir + '). Folder: ' + Dir
  else if IsInsideDir(Dir, NewDir) or IsInsideDir(Dir, ExpandConstant('{autopf}')) or IsInsideDir(Dir, ExpandConstant('{commonpf}')) or
          IsInsideDir(Dir, ExpandConstant('{commonpf32}')) or IsInsideDir(Dir, ExpandConstant('{commonpf64}')) then
    Result := 'Program Files only lets administrators save files, but GAM and its users write to these folders. Choose a folder outside Program Files. Folder: ' + Dir;
end;

// ProgramData lets any user create folders in it, so someone could create the shared folder before setup does (and own
// it), or put files in it that an administrator would later trust. Setup only uses a new or empty folder, then lets only
// administrators change it.
function SharedFolderProblem(Dir: String): String;
var
  FindRec: TFindRec;
begin
  Result := '';
  if not DirExists(Dir) then
    Exit;
  if FindFirst(Dir, FindRec) then
  begin
    if (FindRec.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0 then
      Result := 'The shared folder cannot be a link. Folder: ' + Dir;
    FindClose(FindRec);
  end;
  if (Result = '') and FindFirst(Dir + '\*', FindRec) then
  begin
    try
      repeat
        if (FindRec.Name <> '.') and (FindRec.Name <> '..') then
          Result := 'The shared folder already has files in it, and setup cannot tell who put them there. ' +
                    'Choose a new or empty folder. Folder: ' + Dir;
      until (Result <> '') or not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

function RunIcacls(Params: String): Boolean;
var
  Code: Integer;
begin
  Result := Exec(ExpandConstant('{sys}\icacls.exe'), Params, '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;

// Administrators own it; Administrators and SYSTEM have full control; other users can only read.
// The well-known SIDs work on every Windows language. The folder is checked again after it is locked.
function LockSharedFolder(Dir: String): Boolean;
var
  Quoted: String;
begin
  Result := False;
  if SharedFolderProblem(Dir) <> '' then
    Exit;
  if not ForceDirectories(Dir) then
    Exit;
  Quoted := '"' + Dir + '"';
  Result := RunIcacls(Quoted + ' /setowner *S-1-5-32-544') and
            RunIcacls(Quoted + ' /reset') and
            RunIcacls(Quoted + ' /inheritance:r /grant:r *S-1-5-18:(OI)(CI)F *S-1-5-32-544:(OI)(CI)F *S-1-5-32-545:(OI)(CI)RX') and
            (SharedFolderProblem(Dir) = '');
end;

// Checks the folders of every code that is in use; returns the first problem, or ''
function ChoiceProblem(UsePD, UsePersonal: Boolean; OldDir, NewDir: String): String;
begin
  Result := '';
  if UsePD then
    Result := DataDirProblem(PDDir, OldDir, NewDir);
  if (Result = '') and UsePD then
    Result := SharedFolderProblem(PDDir);
  if (Result = '') and UsePersonal then
    Result := DataDirProblem(PersonalDir, OldDir, NewDir);
end;

// ---- the explanations shown on the second page ----
function StayText(OldDir, NewDir: String): String;
begin
  Result := 'ITEMS THAT STAY WHERE THEY ARE' + #13#10 +
            '- Nothing is touched, so nothing can break. GAM itself goes to ' + NewDir + ' and ' + OldDir + ' is taken off the PATH.' + #13#10 +
            '- They stay in ' + OldDir + '. Every signed-in user of this PC can change files in that folder. If it holds oauth2.txt, oauth2service.json or client_secrets.json, other users can read or replace them.' + #13#10 +
            '- Scripts and scheduled tasks that start ' + OldDir + '\gam.exe by its full path stop working because gam.exe is no longer there. Ones that just run gam keep working.' + #13#10 +
            '- If GAMCFGDIR or gam.cfg point at an item that stays, they keep working as they are.' + #13#10;
end;

function PDText(): String;
begin
  Result := 'ITEMS MOVED TO THE PROGRAMDATA FOLDER (' + PDDir + ')' + #13#10 +
            '- ProgramData is shared by every user of this PC. All users can READ what is moved there, credentials included. Only administrators can add or change files there. The folder must be new or empty.' + #13#10 +
            '- So GAM run by a standard user cannot save changes to a gam.cfg or oauth2.txt kept there. Keep GAMConfig in your LocalAppData folder unless GAM is only run as an administrator.' + #13#10 +
            '- Moved files take the permissions of the new folder, not the old ones.' + #13#10;
end;

function PersonalText(): String;
begin
  Result := 'ITEMS MOVED TO YOUR LOCALAPPDATA FOLDER (' + PersonalDir + ')' + #13#10 +
            '- Only the person who owns the profile, and administrators, can use these files by default. Other users of this PC, and other accounts that run GAM, cannot reach them.' + #13#10 +
            '- Moved files take the permissions of the new folder, not the old ones.' + #13#10 +
            '- Do not choose a folder that OneDrive syncs, because your credentials would be uploaded.' + #13#10;
end;

function MovedText(OldDir: String): String;
begin
  Result := 'FOR EVERY ITEM THAT MOVES' + #13#10 +
            '- It is copied to the new place and then deleted from ' + OldDir + '. An item is skipped, and stays where it is, when the new folder already has one with the same name. Nothing is overwritten. Links are never followed.' + #13#10 +
            '- gam.cfg itself never moves: it stays in ' + OldDir + ' where GAM finds it through GAMCFGDIR. The places it names for GAMWork, GAMConfig and the other folders (config_dir, cache_dir, drive_dir, input_dir and so on) are changed to each item''s new place. A copy named gam.cfg.before-move is kept next to it. GAMCFGDIR (the computer setting and your own user setting) is changed when it pointed at a moved item. Other users of this PC must change their own GAMCFGDIR.' + #13#10 +
            '- NOT changed: batch, PowerShell, XML and other files that contain the old path, and scheduled tasks. Edit them, or they fail with path not found.' + #13#10 +
            '- A folder that is in use (for example a command window open in GAMWork) cannot be removed and stays behind. Setup tells you what stayed.' + #13#10 +
            '- The file GAM-files-moved.txt in each new folder lists everything that was done.' + #13#10;
end;

// One line per group: the names of the items with a given code
function NamesWithCode(Names, Codes: TStringList; Code: Integer): String;
var
  I, N: Integer;
begin
  Result := '';
  N := 0;
  for I := 0 to Names.Count - 1 do
  begin
    if StrToIntDef(Codes[I], 0) = Code then
    begin
      if N > 0 then
        Result := Result + ', ';
      Result := Result + Names[I];
      N := N + 1;
    end;
  end;
end;

function BuildSummary(): String;
var
  OldDir, NewDir, S, L0, L1, L2: String;
begin
  OldDir := PreviousInstallDir();
  NewDir := RemoveBackslashUnlessRoot(WizardDirValue());
  L0 := NamesWithCode(ShownNames, ShownCodes, 0);
  L1 := NamesWithCode(ShownNames, ShownCodes, 1);
  L2 := NamesWithCode(ShownNames, ShownCodes, 2);
  S := '';
  if L0 <> '' then
    S := S + StayText(OldDir, NewDir) + 'Items: ' + L0 + #13#10#13#10;
  if L1 <> '' then
    S := S + PDText() + 'Items: ' + L1 + #13#10#13#10;
  if L2 <> '' then
    S := S + PersonalText() + 'Items: ' + L2 + #13#10#13#10;
  if (L1 <> '') or (L2 <> '') then
    S := S + MovedText(OldDir);
  Result := S;
end;

// ---- page 1: choose, item by item ----
procedure RefreshItemList();
var
  I, Keep: Integer;
begin
  Keep := ItemsList.ItemIndex;
  ItemsList.Items.Clear;
  for I := 0 to ShownNames.Count - 1 do
    if IsPinnedItem(ShownNames[I]) then
      ItemsList.Items.Add(ShownNames[I] + '   -   stays (GAM reads it from here; the paths inside it are updated)')
    else
      ItemsList.Items.Add(ShownNames[I] + '   -   ' + CodeText(StrToIntDef(ShownCodes[I], 0)));
  if (Keep >= 0) and (Keep < ShownNames.Count) then
    ItemsList.ItemIndex := Keep;
end;

procedure ItemSelected(Sender: TObject);
begin
  if (ItemsList.ItemIndex >= 0) and (ItemsList.ItemIndex < ShownCodes.Count) then
  begin
    DestCombo.ItemIndex := StrToIntDef(ShownCodes[ItemsList.ItemIndex], 0);
    // gam.cfg cannot be moved
    DestCombo.Enabled := not IsPinnedItem(ShownNames[ItemsList.ItemIndex]);
  end;
end;

procedure DestChanged(Sender: TObject);
begin
  if (ItemsList.ItemIndex >= 0) and (ItemsList.ItemIndex < ShownCodes.Count) and (not IsPinnedItem(ShownNames[ItemsList.ItemIndex])) then
  begin
    ShownCodes[ItemsList.ItemIndex] := IntToStr(DestCombo.ItemIndex);
    RefreshItemList();
  end;
end;

procedure ApplyToAll(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to ShownCodes.Count - 1 do
  begin
    if not IsPinnedItem(ShownNames[I]) then
      ShownCodes[I] := IntToStr(DestCombo.ItemIndex);
  end;
  RefreshItemList();
end;

procedure PDBrowseClick(Sender: TObject);
var
  Dir: String;
begin
  Dir := PDEdit.Text;
  if BrowseForFolder('Choose the ProgramData folder for your GAM files', Dir, True) then
    PDEdit.Text := Dir;
end;

procedure PersonalBrowseClick(Sender: TObject);
var
  Dir: String;
begin
  Dir := PersonalEdit.Text;
  if BrowseForFolder('Choose your own folder for your GAM files', Dir, True) then
    PersonalEdit.Text := Dir;
end;

function MakeLabel(Page: TWizardPage; Top, Wide: Integer; Text: String): TNewStaticText;
begin
  Result := TNewStaticText.Create(Page);
  Result.Parent := Page.Surface;
  Result.Left := 0;
  Result.Top := Top;
  Result.Width := Wide;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.Height := ScaleY(16);
  Result.Caption := Text;
end;

procedure CreateDataPages();
var
  Wide, BrowseWide: Integer;
begin
  DataPage := CreateCustomPage(wpSelectDir, 'Your files in the old GAM folder',
                               'GAM is moving to a new folder. Choose what happens to each file and folder you keep in the old one.');
  Wide := DataPage.SurfaceWidth;
  BrowseWide := ScaleX(80);

  ItemsLabel := MakeLabel(DataPage, 0, Wide, 'GAM did not install these. Pick an item, then choose where it goes:');

  ItemsList := TNewListBox.Create(DataPage);
  ItemsList.Parent := DataPage.Surface;
  ItemsList.Left := 0;
  ItemsList.Top := ScaleY(18);
  ItemsList.Width := Wide;
  ItemsList.Height := ScaleY(110);
  ItemsList.OnClick := @ItemSelected;

  DestLabel := MakeLabel(DataPage, ScaleY(136), ScaleX(80), 'Selected item:');
  DestCombo := TNewComboBox.Create(DataPage);
  DestCombo.Parent := DataPage.Surface;
  DestCombo.Style := csDropDownList;
  DestCombo.Left := ScaleX(80);
  DestCombo.Top := ScaleY(133);
  DestCombo.Width := Wide - ScaleX(80) - BrowseWide - ScaleX(8);
  DestCombo.Items.Add('Stay where it is');
  DestCombo.Items.Add('Move to the ProgramData folder');
  DestCombo.Items.Add('Move to your LocalAppData folder');
  DestCombo.ItemIndex := 0;
  DestCombo.OnChange := @DestChanged;

  ApplyAllButton := TNewButton.Create(DataPage);
  ApplyAllButton.Parent := DataPage.Surface;
  ApplyAllButton.Width := BrowseWide;
  ApplyAllButton.Height := ScaleY(23);
  ApplyAllButton.Left := Wide - BrowseWide;
  ApplyAllButton.Top := ScaleY(132);
  ApplyAllButton.Caption := 'Same for all';
  ApplyAllButton.OnClick := @ApplyToAll;

  PDLabel := MakeLabel(DataPage, ScaleY(170), Wide, 'ProgramData folder (shared by all users of this PC):');
  PDEdit := TNewEdit.Create(DataPage);
  PDEdit.Parent := DataPage.Surface;
  PDEdit.Left := 0;
  PDEdit.Top := ScaleY(187);
  PDEdit.Width := Wide - BrowseWide - ScaleX(8);
  PDEdit.Text := PDDir;
  PDBrowse := TNewButton.Create(DataPage);
  PDBrowse.Parent := DataPage.Surface;
  PDBrowse.Width := BrowseWide;
  PDBrowse.Height := ScaleY(23);
  PDBrowse.Left := Wide - BrowseWide;
  PDBrowse.Top := ScaleY(186);
  PDBrowse.Caption := 'Browse...';
  PDBrowse.OnClick := @PDBrowseClick;

  PersonalLabel := MakeLabel(DataPage, ScaleY(222), Wide, 'Your LocalAppData folder (your files only):');
  PersonalEdit := TNewEdit.Create(DataPage);
  PersonalEdit.Parent := DataPage.Surface;
  PersonalEdit.Left := 0;
  PersonalEdit.Top := ScaleY(239);
  PersonalEdit.Width := Wide - BrowseWide - ScaleX(8);
  PersonalEdit.Text := PersonalDir;
  PersonalBrowse := TNewButton.Create(DataPage);
  PersonalBrowse.Parent := DataPage.Surface;
  PersonalBrowse.Width := BrowseWide;
  PersonalBrowse.Height := ScaleY(23);
  PersonalBrowse.Left := Wide - BrowseWide;
  PersonalBrowse.Top := ScaleY(238);
  PersonalBrowse.Caption := 'Browse...';
  PersonalBrowse.OnClick := @PersonalBrowseClick;

  // The second page repeats the choices with what each one means
  SummaryPage := CreateCustomPage(DataPage.ID, 'What will happen to your files',
                                  'Read this before you continue. Use Back to change a choice.');
  SummaryMemo := TNewMemo.Create(SummaryPage);
  SummaryMemo.Parent := SummaryPage.Surface;
  SummaryMemo.Left := 0;
  SummaryMemo.Top := 0;
  SummaryMemo.Width := SummaryPage.SurfaceWidth;
  SummaryMemo.Height := SummaryPage.SurfaceHeight;
  SummaryMemo.ReadOnly := True;
  SummaryMemo.ScrollBars := ssVertical;
end;

// ---- keeping GAM in the old folder, hardened ----
const
  CHOICE_KEY = 'SOFTWARE\GAM7';
  CHOICE_VALUE = 'KeptInDriveRoot';

var
  KeepPage: TInputOptionWizardPage;

function WasKeptInDriveRoot(): Boolean;
var
  Value: Cardinal;
begin
  // The choice belongs to an install; a value left behind by an uninstalled one is ignored
  Result := RegKeyExists(HKEY_LOCAL_MACHINE, UNINSTALL_KEY) and
            RegQueryDWordValue(HKEY_LOCAL_MACHINE, CHOICE_KEY, CHOICE_VALUE, Value) and (Value = 1);
end;

// An all-users install into the drive root folder is locked down, unless /HARDEN=NO was given
function Hardening(): Boolean;
var
  Dir, Switch: String;
  IsDefault: Boolean;
begin
  Dir := RemoveBackslashUnlessRoot(WizardDirValue());
  Switch := Lowercase(ExpandConstant('{param:HARDEN|}'));
  IsDefault := IsOldDefaultDir(Dir);
  // A silent upgrade of a GAM somewhere else changes its permissions only when /HARDEN=YES asks for it
  Result := IsAdminInstallMode() and (IsDefault or IsOldDir(Dir)) and (Switch <> 'no') and
            (IsDefault or (Switch = 'yes') or not WizardSilent());
end;

// The account that keeps write access to its own files: the person running setup
function SetupAccount(): String;
var
  Name: String;
begin
  Name := GetEnv('USERNAME');
  if (Name = '') or (Copy(Name, Length(Name), 1) = '$') then
    Result := ''
  else
    Result := GetEnv('USERDOMAIN') + '\' + Name;
end;

// Only administrators can change the folder and the GAM program. The user's own files and folders stay writable
// by the person running setup, and only they and administrators can read the sign-in files.
procedure HardenFolder(Dir: String);
var
  FindRec: TFindRec;
  Item, Ext, Account: String;
  Failed: Integer;
  IsDir: Boolean;
begin
  Account := SetupAccount();
  Failed := 0;
  if not RunIcacls('"' + Dir + '" /setowner *S-1-5-32-544') then
    Failed := Failed + 1;
  if not RunIcacls('"' + Dir + '" /inheritance:r /grant:r *S-1-5-18:(OI)(CI)F *S-1-5-32-544:(OI)(CI)F *S-1-5-32-545:(OI)(CI)RX') then
    Failed := Failed + 1;
  if FindFirst(Dir + '\*', FindRec) then
  begin
    try
      repeat
        // Links could lead anywhere and are never followed
        if (FindRec.Name <> '.') and (FindRec.Name <> '..') and ((FindRec.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) = 0) then
        begin
          Item := '"' + Dir + '\' + FindRec.Name + '"';
          IsDir := (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0;
          Ext := Lowercase(ExtractFileExt(FindRec.Name));
          if IsInstalledItem(FindRec.Name) then
          begin
            // Drop any permission somebody added to a program file
            if not RunIcacls(Item + ' /setowner *S-1-5-32-544 /T /L /C /Q') then
              Failed := Failed + 1;
            if not RunIcacls(Item + ' /reset /T /L /C /Q') then
              Failed := Failed + 1;
          end
          else if IsCredentialFile(FindRec.Name) then
          begin
            if not RunIcacls(Item + ' /inheritance:r /grant:r *S-1-5-18:F *S-1-5-32-544:F') then
              Failed := Failed + 1;
            if (Account <> '') and not RunIcacls(Item + ' /grant "' + Account + ':M"') then
              Failed := Failed + 1;
          end
          // A library next to gam.exe would be loaded by it, so those never become writable
          else if (Account <> '') and (Ext <> '.exe') and (Ext <> '.dll') and (Ext <> '.pyd') then
          begin
            if IsDir then
            begin
              if not RunIcacls(Item + ' /grant "' + Account + ':(OI)(CI)M"') then
                Failed := Failed + 1;
            end
            else if not RunIcacls(Item + ' /grant "' + Account + ':M"') then
              Failed := Failed + 1;
          end;
        end;
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
  if Failed > 0 then
  begin
    Log('Hardening ' + Dir + ' failed for ' + IntToStr(Failed) + ' step(s)');
    SuppressibleMsgBox('GAM was installed, but ' + Dir + ' could not be completely locked down. Check its permissions.',
                       mbError, MB_OK, IDOK);
  end;
end;

procedure CreateKeepPage();
var
  Dir, OldDir: String;
begin
  OldDir := PreviousInstallDir();
  if OldDir = '' then
    OldDir := ExpandConstant('{sd}\GAM7');
  KeepPage := CreateInputOptionPage(wpLicense, 'Where GAM lives', 'GAM is now in ' + OldDir + '.',
    'Either way, only administrators will be able to change the GAM program.' + #13#10#13#10 +
    'Keeping ' + OldDir + ' means scripts that use its full path keep working. Your own files and folders there stay ' +
    'writable by you only. If GAM also keeps oauth2.txt or gam.cfg in that folder, GAM will then need a Run as ' +
    'administrator window.', True, False);
  KeepPage.Add('Move GAM to Program Files (recommended)');
  KeepPage.Add('Keep GAM in ' + OldDir + ' and harden it');
  Dir := ExpandConstant('{param:DIR|}');
  // A folder somebody chose themselves is kept unless they ask to move it
  if WasKeptInDriveRoot() or not IsOldDefaultDir(OldDir) or
     ((Dir <> '') and IsOldDir(RemoveBackslashUnlessRoot(Dir))) then
    KeepPage.SelectedValueIndex := 1
  else
    KeepPage.SelectedValueIndex := 0;
end;

procedure InitializeWizard();
var
  Mode, Folder, Plan, Item, CodeName: String;
  P, E, Code, I: Integer;
begin
  // A folder given on the command line with /DIR= is used as it is
  if (ExpandConstant('{param:DIR|}') = '') and (PreviousInstallDir() <> '') then
  begin
    if IsOldDefaultDir(PreviousInstallDir()) and not WasKeptInDriveRoot() then
      WizardForm.DirEdit.Text := ExpandConstant('{autopf}\GAM7')
    else
      WizardForm.DirEdit.Text := PreviousInstallDir();
  end;
  ChoiceNames := TStringList.Create;
  ChoiceCodes := TStringList.Create;
  ShownNames := TStringList.Create;
  ShownCodes := TStringList.Create;
  // The ProgramData folder, and the personal folder: the profile of the person running setup, outside the OneDrive folders
  PDDir := ExpandConstant('{commonappdata}\GAM7');
  PersonalDir := ExpandConstant('{localappdata}\GAM7');
  // Command line choices; the wizard shows them as the starting choice
  SilentCode := 0;
  Mode := Lowercase(ExpandConstant('{param:OLDFILES|leave}'));
  Folder := Trim(ExpandConstant('{param:OLDFILESDIR|}'));
  if Mode = 'programdata' then
    SilentCode := 1
  else if (Mode = 'move') and (Folder <> '') then
  begin
    SilentCode := 2;
    PersonalDir := RemoveBackslashUnlessRoot(Folder);
  end
  else if Mode = 'move' then
    Log('/OLDFILES=MOVE needs /OLDFILESDIR=<folder>; the files will stay where they are');
  // /OLDFILESPLAN: item=stay|programdata|personal, separated by semicolons
  Plan := Trim(ExpandConstant('{param:OLDFILESPLAN|}'));
  while Plan <> '' do
  begin
    P := Pos(';', Plan);
    if P = 0 then
    begin
      Item := Plan;
      Plan := '';
    end
    else
    begin
      Item := Copy(Plan, 1, P - 1);
      Plan := Copy(Plan, P + 1, Length(Plan));
    end;
    // the last = splits the name from the decision (a file name may contain =)
    E := 0;
    for I := 1 to Length(Item) do
    begin
      if Item[I] = '=' then
        E := I;
    end;
    if E > 1 then
    begin
      CodeName := Lowercase(Trim(Copy(Item, E + 1, Length(Item))));
      Item := Trim(Copy(Item, 1, E - 1));
      Code := -1;
      if CodeName = 'stay' then
        Code := 0
      else if CodeName = 'programdata' then
        Code := 1
      else if (CodeName = 'personal') and (Folder <> '') then
        Code := 2;
      if Code >= 0 then
      begin
        ChoiceNames.Add(Item);
        ChoiceCodes.Add(IntToStr(Code));
      end
      else
        Log('OLDFILESPLAN entry ignored (the item stays): ' + Item + '=' + CodeName + '; personal needs /OLDFILESDIR');
    end;
  end;
  CreateDataPages();
  CreateKeepPage();
end;

// Show the pages only when there is something to choose about
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if PageID = KeepPage.ID then
    Result := PreviousInstallDir() = '';
  if (PageID = DataPage.ID) or (PageID = SummaryPage.ID) then
    Result := not NeedDataChoice();
end;

procedure CurPageChanged(CurPageID: Integer);
var
  Items: TStringList;
  I, J: Integer;
begin
  if CurPageID = DataPage.ID then
  begin
    // The list is read again each time the page is shown, so it matches the folder as it is now. Earlier choices
    // are kept for items that are still there; new items start with the command line choice (stay by default).
    Items := TStringList.Create;
    try
      ListOldItems(PreviousInstallDir(), Items);
      ShownNames.Clear;
      ShownCodes.Clear;
      for I := 0 to Items.Count - 1 do
      begin
        ShownNames.Add(Items[I]);
        J := ChoiceNames.IndexOf(Items[I]);
        // gam.cfg never moves, so it must not be listed or counted with the items that do
        if IsPinnedItem(Items[I]) then
          ShownCodes.Add('0')
        else if J >= 0 then
          ShownCodes.Add(ChoiceCodes[J])
        else
          ShownCodes.Add(IntToStr(SilentCode));
      end;
    finally
      Items.Free;
    end;
    ItemsList.ItemIndex := -1;
    RefreshItemList();
    if ShownNames.Count > 0 then
    begin
      ItemsList.ItemIndex := 0;
      ItemSelected(nil);
    end;
  end
  else if CurPageID = SummaryPage.ID then
    SummaryMemo.Text := BuildSummary();
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Problem: String;
  I, J: Integer;
  UsePD, UsePersonal: Boolean;
begin
  Result := True;
  if (CurPageID = KeepPage.ID) and (not WizardSilent) then
  begin
    if KeepPage.SelectedValueIndex = 1 then
      WizardForm.DirEdit.Text := PreviousInstallDir()
    else
      WizardForm.DirEdit.Text := ExpandConstant('{autopf}\GAM7');
  end;
  // A silent install never shows these pages; its choice comes only from /OLDFILES= and /OLDFILESDIR=
  if (CurPageID = DataPage.ID) and (not WizardSilent) then
  begin
    PDDir := RemoveBackslashUnlessRoot(Trim(PDEdit.Text));
    PersonalDir := RemoveBackslashUnlessRoot(Trim(PersonalEdit.Text));
    UsePD := False;
    UsePersonal := False;
    for I := 0 to ShownCodes.Count - 1 do
    begin
      if StrToIntDef(ShownCodes[I], 0) = 1 then
        UsePD := True;
      if StrToIntDef(ShownCodes[I], 0) = 2 then
        UsePersonal := True;
    end;
    Problem := ChoiceProblem(UsePD, UsePersonal, PreviousInstallDir(), RemoveBackslashUnlessRoot(WizardDirValue()));
    if Problem <> '' then
    begin
      MsgBox(Problem, mbError, MB_OK);
      Result := False;
      Exit;
    end;
    // Remember the choices (also if the user goes back and the item list is read again)
    for I := 0 to ShownNames.Count - 1 do
    begin
      J := ChoiceNames.IndexOf(ShownNames[I]);
      if J >= 0 then
        ChoiceCodes[J] := ShownCodes[I]
      else
      begin
        ChoiceNames.Add(ShownNames[I]);
        ChoiceCodes.Add(ShownCodes[I]);
      end;
    end;
    WizardChoices := True;
  end;
end;

// The last page before the install repeats the choice
function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo, MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
var
  N0, N1, N2: Integer;
  I: Integer;
begin
  Result := MemoDirInfo;
  if NeedDataChoice() then
  begin
    N0 := 0;
    N1 := 0;
    N2 := 0;
    for I := 0 to ShownCodes.Count - 1 do
    begin
      case StrToIntDef(ShownCodes[I], 0) of
        1: N1 := N1 + 1;
        2: N2 := N2 + 1;
      else
        N0 := N0 + 1;
      end;
    end;
    Result := Result + NewLine + NewLine + 'Your own files in ' + PreviousInstallDir() + ':' + NewLine +
              Space + IntToStr(N0) + ' stay where they are' + NewLine +
              Space + IntToStr(N1) + ' move to ' + PDDir + NewLine +
              Space + IntToStr(N2) + ' move to ' + PersonalDir;
  end;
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
    if (CompareText(RemoveBackslashUnlessRoot(Trim(Item)), Dir) = 0) or (CompareText(Trim(Item), Dir + '\gam.exe') = 0) then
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

// Copy text, replacing each place where FromPath is followed by one of the Terminators (or the end of the text)
// with ToPath. Upper and lower case do not matter. Count goes up by one for each replacement.
function ReplacePathNoCase(Text, FromPath, ToPath, Terminators: String; var Count: Integer): String;
var
  LowText, LowFrom, Output, NextChar: String;
  P: Integer;
begin
  LowText := Lowercase(Text);
  LowFrom := Lowercase(FromPath);
  Output := '';
  while True do
  begin
    P := Pos(LowFrom, LowText);
    if P = 0 then
      Break;
    if P + Length(LowFrom) > Length(LowText) then
      NextChar := ''
    else
      NextChar := Copy(LowText, P + Length(LowFrom), 1);
    if (NextChar = '') or (Pos(NextChar, Terminators) > 0) then
    begin
      Output := Output + Copy(Text, 1, P - 1) + ToPath;
      Count := Count + 1;
    end
    else
      Output := Output + Copy(Text, 1, P - 1 + Length(FromPath));
    Text := Copy(Text, P + Length(FromPath), Length(Text));
    LowText := Copy(LowText, P + Length(LowFrom), Length(LowText));
  end;
  Result := Output + Text;
end;

// The folder an item was moved to ('' when it was not moved)
function MovedTo(Name: String; MovedNames, MovedDests: TStringList): String;
var
  I: Integer;
begin
  Result := '';
  I := MovedNames.IndexOf(Name);
  if I >= 0 then
    Result := MovedDests[I];
end;

// '' unless every item in the old folder moved and they all went to the same folder; then that folder
function UniformDest(MovedNames, MovedDests: TStringList; AllMoved: Boolean): String;
var
  I: Integer;
begin
  Result := '';
  if (not AllMoved) or (MovedDests.Count = 0) then
    Exit;
  Result := MovedDests[0];
  for I := 1 to MovedDests.Count - 1 do
  begin
    if CompareText(MovedDests[I], Result) <> 0 then
    begin
      Result := '';
      Exit;
    end;
  end;
end;

// Returns where the old path ended up after the move, or '' when it did not move
function MapOldPath(Path, OldDir: String; MovedNames, MovedDests: TStringList; AllMoved: Boolean): String;
var
  Whole, Rest, Top, Dest: String;
  P: Integer;
begin
  Result := '';
  if not IsInsideDir(Path, OldDir) then
    Exit;
  Whole := RemoveBackslashUnlessRoot(Path);
  Rest := Copy(Whole, Length(OldDir) + 2, Length(Whole));
  if Rest = '' then
  begin
    // The old folder itself: gam.cfg stays there, so GAMCFGDIR keeps naming it
    if FileExists(OldDir + '\gam.cfg') then
      Exit;
    // Otherwise it only moved when everything in it moved to one place
    Result := UniformDest(MovedNames, MovedDests, AllMoved);
    Exit;
  end;
  P := Pos('\', Rest);
  if P = 0 then
    Top := Rest
  else
    Top := Copy(Rest, 1, P - 1);
  Dest := MovedTo(Top, MovedNames, MovedDests);
  if Dest <> '' then
    Result := Dest + '\' + Rest;
end;

procedure AddIfNew(List: TStringList; Item: String);
begin
  if List.IndexOf(Item) < 0 then
    List.Add(Item);
end;

procedure AddNote(Notes: TStringList; Line: String);
begin
  Notes.Add(Line);
  Log(Line);
end;

// Change the old folder paths inside one gam.cfg to where the items moved. Only plain ASCII files are rewritten, so
// no other character can be damaged; a copy of the original is kept first.
procedure FixConfigFile(CfgFile, OldDir: String; MovedNames, MovedDests: TStringList; AllMoved: Boolean; Notes: TStringList);
var
  Raw: AnsiString;
  Text, NewText, FromPath, ToPath, FromSlash, ToSlash, Uniform: String;
  I, Total: Integer;
  Ascii: Boolean;
begin
  if not FileExists(CfgFile) then
    Exit;
  if not LoadStringFromFile(CfgFile, Raw) then
  begin
    AddNote(Notes, 'Could not read ' + CfgFile + '; its paths were not changed.');
    Exit;
  end;
  Text := Raw;
  Ascii := True;
  for I := 1 to Length(Text) do
  begin
    if Ord(Text[I]) > 127 then
    begin
      Ascii := False;
      Break;
    end;
  end;
  if not Ascii then
  begin
    AddNote(Notes, CfgFile + ' has characters other than plain ASCII; its paths were not changed. Edit it yourself if it names ' + OldDir + '.');
    Exit;
  end;
  NewText := Text;
  Total := 0;
  for I := 0 to MovedNames.Count - 1 do
  begin
    FromPath := OldDir + '\' + MovedNames[I];
    ToPath := MovedDests[I] + '\' + MovedNames[I];
    NewText := ReplacePathNoCase(NewText, FromPath, ToPath, '\/"'';' + #13 + #10, Total);
    FromSlash := FromPath;
    ToSlash := ToPath;
    StringChangeEx(FromSlash, '\', '/', True);
    StringChangeEx(ToSlash, '\', '/', True);
    NewText := ReplacePathNoCase(NewText, FromSlash, ToSlash, '\/"'';' + #13 + #10, Total);
  end;
  Uniform := UniformDest(MovedNames, MovedDests, AllMoved);
  if Uniform <> '' then
  begin
    // A setting that names the old folder itself (for example config_dir) now means the new folder
    NewText := ReplacePathNoCase(NewText, OldDir, Uniform, '"'';' + #13 + #10, Total);
    FromSlash := OldDir;
    ToSlash := Uniform;
    StringChangeEx(FromSlash, '\', '/', True);
    StringChangeEx(ToSlash, '\', '/', True);
    NewText := ReplacePathNoCase(NewText, FromSlash, ToSlash, '"'';' + #13 + #10, Total);
  end;
  if Total = 0 then
    Exit;
  if not FileCopy(CfgFile, CfgFile + '.before-move', True) then
  begin
    AddNote(Notes, 'Could not save a copy of ' + CfgFile + ' (is there already a .before-move copy?); its paths were not changed.');
    Exit;
  end;
  if SaveStringToFile(CfgFile, AnsiString(NewText), False) then
    AddNote(Notes, 'Changed ' + IntToStr(Total) + ' path(s) in ' + CfgFile + ' (original saved as gam.cfg.before-move).')
  else
    AddNote(Notes, 'Could not write ' + CfgFile + '; its paths were not changed.');
end;

// Follow the moved items in one GAMCFGDIR setting; the gam.cfg it names is added to CfgFiles to be fixed
procedure FixCfgDirSetting(RootKey: Integer; SubKey, Scope, OldDir: String; MovedNames, MovedDests: TStringList; AllMoved: Boolean;
                           CfgFiles, Notes: TStringList);
var
  Value, Mapped: String;
begin
  if not RegQueryStringValue(RootKey, SubKey, CFGDIR_VARIABLE, Value) then
    Exit;
  Value := RemoveBackslashUnlessRoot(Trim(Value));
  if Value = '' then
    Exit;
  Mapped := MapOldPath(Value, OldDir, MovedNames, MovedDests, AllMoved);
  if Mapped <> '' then
  begin
    if Pos('%', Value) > 0 then
      AddNote(Notes, CFGDIR_VARIABLE + ' (' + Scope + ') contains a % variable and was not changed: ' + Value)
    else if RegWriteStringValue(RootKey, SubKey, CFGDIR_VARIABLE, Mapped) then
    begin
      AddNote(Notes, CFGDIR_VARIABLE + ' (' + Scope + ') changed from ' + Value + ' to ' + Mapped);
      AddIfNew(CfgFiles, Mapped + '\gam.cfg');
    end
    else
      AddNote(Notes, 'Could not change ' + CFGDIR_VARIABLE + ' (' + Scope + '); it still says ' + Value + '. Change it yourself to ' + Mapped);
  end
  else if IsInsideDir(Value, OldDir) then
  begin
    AddNote(Notes, CFGDIR_VARIABLE + ' (' + Scope + ') still points to ' + Value + ' because that item stays where it is.');
    // Its gam.cfg may still name items that moved
    AddIfNew(CfgFiles, Value + '\gam.cfg');
  end
  else
    // It names another folder; the gam.cfg there may still use paths inside the old folder
    AddIfNew(CfgFiles, Value + '\gam.cfg');
end;

// 0 = moved, 1 = left alone (a link), 2 = left alone (the new folder has an item with that name),
// 3 = could not be moved completely, 4 = no longer there, 5 = moved, but the emptied folder is still there (in use)
function MoveOneItem(SrcDir, DstDir, Name: String): Integer;
var
  FindRec: TFindRec;
  Src, Dst, Params: String;
  IsDir, IsLink: Boolean;
  Code: Integer;
begin
  Result := 3;
  Src := SrcDir + '\' + Name;
  Dst := DstDir + '\' + Name;
  if not FindFirst(Src, FindRec) then
  begin
    Result := 4;
    Exit;
  end;
  try
    IsDir := (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0;
    IsLink := (FindRec.Attributes and FILE_ATTRIBUTE_REPARSE_POINT) <> 0;
  finally
    FindClose(FindRec);
  end;
  // A link (junction or symbolic link) could lead anywhere; it is never followed or moved
  if IsLink then
  begin
    Result := 1;
    Exit;
  end;
  // Never overwrite something that is already in the new folder
  if FileExists(Dst) or DirExists(Dst) then
  begin
    Result := 2;
    Exit;
  end;
  // robocopy copies first and deletes the source only after the copy; /COPY:DAT leaves out the old permissions so the
  // new folder's permissions apply; /XJ /XJD /XJF skip junctions and links inside folders; exit codes 0 to 7 mean success
  if IsDir then
    Params := '"' + Src + '" "' + Dst + '" /E /MOVE /COPY:DAT /DCOPY:DAT /XJ /XJD /XJF /R:2 /W:1 /NFL /NDL /NJH /NJS /NP'
  else
    Params := '"' + SrcDir + '" "' + DstDir + '" "' + Name + '" /MOV /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP';
  if Exec(ExpandConstant('{sys}\robocopy.exe'), Params, '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code < 8) then
  begin
    Result := 0;
    // robocopy may copy everything but be unable to delete a folder that a program is using
    if IsDir and DirExists(Src) then
      Result := 5;
  end
  else
    Result := 3;
end;

// Runs after the new GAM is installed. A problem here never stops or undoes the install: robocopy deletes a source
// only after it has copied it, so anything that cannot be moved is simply still in the old folder.
procedure MoveOldFiles();
var
  Items, MovedNames, MovedDests, UsedDests, Left, Notes, CfgFiles: TStringList;
  I, Status: Integer;
  AllMoved, AnyMove, SharedUsed, SharedLocked: Boolean;
  Name, Folder, Summary: String;
begin
  if OldInstallDir = '' then
    Exit;
  Items := TStringList.Create;
  MovedNames := TStringList.Create;
  MovedDests := TStringList.Create;
  UsedDests := TStringList.Create;
  Left := TStringList.Create;
  Notes := TStringList.Create;
  CfgFiles := TStringList.Create;
  try
    // Whatever is still in the old folder now is what the old uninstaller did not remove
    ListOldItems(OldInstallDir, Items);
    if Items.Count = 0 then
    begin
      RemoveDir(OldInstallDir);
      Exit;
    end;
    AnyMove := False;
    SharedUsed := False;
    for I := 0 to Items.Count - 1 do
    begin
      if CodeOfItem(Items[I]) > 0 then
        AnyMove := True;
      if CodeOfItem(Items[I]) = 1 then
        SharedUsed := True;
    end;
    if not AnyMove then
    begin
      Log('Every item stays in ' + OldInstallDir);
      Exit;
    end;
    AddNote(Notes, 'GAM setup moved files out of ' + OldInstallDir + ' on ' + GetDateTimeString('mm/dd/yyyy hh:nn:ss', '-', ':'));
    AddNote(Notes, '');
    // Lock the shared folder before anything is put in it
    SharedLocked := SharedUsed and LockSharedFolder(PDDir);
    for I := 0 to Items.Count - 1 do
    begin
      Name := Items[I];
      // gam.cfg stays; only the paths inside it change (below)
      if IsPinnedItem(Name) then
      begin
        AddNote(Notes, 'Stays (GAM reads it from here): ' + Name);
        Continue;
      end;
      Folder := FolderOfCode(CodeOfItem(Name));
      if Folder = '' then
      begin
        Left.Add(Name);
        AddNote(Notes, 'Stays (your choice): ' + Name);
        Continue;
      end;
      if (CodeOfItem(Name) = 1) and not SharedLocked then
      begin
        Left.Add(Name);
        AddNote(Notes, 'Left (' + Folder + ' could not be made safe): ' + Name);
        Continue;
      end;
      if not ForceDirectories(Folder) then
      begin
        Left.Add(Name);
        AddNote(Notes, 'Left (could not create ' + Folder + '): ' + Name);
        Continue;
      end;
      Status := MoveOneItem(OldInstallDir, Folder, Name);
      case Status of
        0: begin MovedNames.Add(Name); MovedDests.Add(Folder); AddIfNew(UsedDests, Folder); AddNote(Notes, 'Moved to ' + Folder + ': ' + Name); end;
        1: begin Left.Add(Name); AddNote(Notes, 'Left (a link, never followed): ' + Name); end;
        2: begin Left.Add(Name); AddNote(Notes, 'Left (' + Folder + ' already has one with this name): ' + Name); end;
        4: AddNote(Notes, 'Gone before it could be moved: ' + Name);
        5: begin
             MovedNames.Add(Name);
             MovedDests.Add(Folder);
             AddIfNew(UsedDests, Folder);
             AddNote(Notes, 'Moved to ' + Folder + ': ' + Name + ' (the empty folder is still in the old folder because a program is using it; delete it later)');
           end;
      else
        begin
          Left.Add(Name);
          AddNote(Notes, 'Left (could not be moved completely, it may be in use; check both folders): ' + Name);
        end;
      end;
    end;
    AllMoved := (Left.Count = 0);

    // GAMCFGDIR for the computer and for the person running setup, and the gam.cfg files that go with them
    FixCfgDirSetting(HKEY_LOCAL_MACHINE, ENVIRONMENT_KEY, 'computer', OldInstallDir, MovedNames, MovedDests, AllMoved, CfgFiles, Notes);
    FixCfgDirSetting(HKEY_CURRENT_USER, 'Environment', 'user', OldInstallDir, MovedNames, MovedDests, AllMoved, CfgFiles, Notes);
    AddIfNew(CfgFiles, OldInstallDir + '\gam.cfg');
    AddIfNew(CfgFiles, ExpandConstant('{%USERPROFILE}') + '\.gam\gam.cfg');
    for I := 0 to UsedDests.Count - 1 do
      AddIfNew(CfgFiles, UsedDests[I] + '\gam.cfg');
    for I := 0 to MovedNames.Count - 1 do
      AddIfNew(CfgFiles, MovedDests[I] + '\' + MovedNames[I] + '\gam.cfg');
    for I := 0 to CfgFiles.Count - 1 do
      FixConfigFile(CfgFiles[I], OldInstallDir, MovedNames, MovedDests, AllMoved, Notes);

    if FileExists(OldInstallDir + '\gam.cfg') and (UniformDest(MovedNames, MovedDests, AllMoved) = '') and (MovedNames.Count > 0) then
      AddNote(Notes, 'gam.cfg stays in ' + OldInstallDir + '. If its config_dir names that folder, set config_dir to the folder that now holds oauth2.txt, oauth2service.json and client_secrets.json (gam config config_dir <folder> save).');
    AddNote(Notes, '');
    AddNote(Notes, 'NOT changed by setup: batch, PowerShell, XML and other files that contain ' + OldInstallDir + ', scheduled tasks,');
    AddNote(Notes, 'and the GAMCFGDIR setting of any other user of this computer. Look for the old path and edit it.');
    // The old folder goes away only when it is empty; RemoveDir never deletes a folder that has anything in it
    if RemoveDir(OldInstallDir) then
      AddNote(Notes, 'The old folder ' + OldInstallDir + ' was empty and was removed.');
    for I := 0 to UsedDests.Count - 1 do
      Notes.SaveToFile(UsedDests[I] + '\GAM-files-moved.txt');

    if not WizardSilent then
    begin
      Summary := IntToStr(MovedNames.Count) + ' item(s) were moved.';
      if Left.Count > 0 then
        Summary := Summary + #13#10 + IntToStr(Left.Count) + ' item(s) are still in ' + OldInstallDir + '.';
      Summary := Summary + #13#10#13#10 + 'Scripts and scheduled tasks that contain the old path are not changed. See GAM-files-moved.txt in the new folder(s).';
      MsgBox(Summary, mbInformation, MB_OK);
    end;
  finally
    CfgFiles.Free;
    Notes.Free;
    Left.Free;
    UsedDests.Free;
    MovedDests.Free;
    MovedNames.Free;
    Items.Free;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  OldDir, NewDir, Problem: String;
  Code, I: Integer;
  UsePD, UsePersonal: Boolean;
begin
  Result := '';
  OldInstallDir := '';
  OldDir := PreviousInstallDir();
  NewDir := RemoveBackslashUnlessRoot(WizardDirValue());
  if (OldDir <> '') and (CompareText(OldDir, NewDir) <> 0) then
  begin
    // Check the folders for the user's files before anything is changed
    UsePD := False;
    UsePersonal := False;
    if WizardChoices then
    begin
      for I := 0 to ChoiceCodes.Count - 1 do
      begin
        if StrToIntDef(ChoiceCodes[I], 0) = 1 then
          UsePD := True;
        if StrToIntDef(ChoiceCodes[I], 0) = 2 then
          UsePersonal := True;
      end;
    end
    else
    begin
      UsePD := (SilentCode = 1);
      UsePersonal := (SilentCode = 2);
      for I := 0 to ChoiceCodes.Count - 1 do
      begin
        if StrToIntDef(ChoiceCodes[I], 0) = 1 then
          UsePD := True;
        if StrToIntDef(ChoiceCodes[I], 0) = 2 then
          UsePersonal := True;
      end;
    end;
    Problem := ChoiceProblem(UsePD, UsePersonal, OldDir, NewDir);
    if Problem <> '' then
    begin
      Result := Problem;
      Exit;
    end;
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
    // Kept for the step after the install, when the uninstall entry no longer names the old folder
    OldInstallDir := OldDir;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssInstall) and Hardening() then
    // lib holds only GAM's own files; starting empty removes anything somebody else put in it
    DelTree(ExpandConstant('{app}\lib'), True, True, True);
  if CurStep = ssPostInstall then
  begin
    if OldInstallDir <> '' then
      RemoveOldProgramFiles(OldInstallDir);
    MoveOldFiles();
    if Hardening() then
    begin
      HardenFolder(ExpandConstant('{app}'));
      RegWriteDWordValue(HKEY_LOCAL_MACHINE, CHOICE_KEY, CHOICE_VALUE, 1);
    end
    else if IsAdminInstallMode() then
      RegDeleteKeyIncludingSubkeys(HKEY_LOCAL_MACHINE, CHOICE_KEY);
  end;
end;
