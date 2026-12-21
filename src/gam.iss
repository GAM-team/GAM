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
// not installed by GAM (your own scripts, CSV files, GAMWork, GAMConfig) are handled by section 8 below.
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

// --- 8. FILES YOU KEEP IN THE OLD FOLDER ---
// Many people keep their own files in the old GAM folder: a GAMWork or GAMConfig folder, oauth2.txt,
// oauth2service.json, gam.cfg, batch files, CSV files. The old uninstaller removes only the files the installer put
// there, so everything else is still in the old folder after the old GAM is gone. When there is something left, the
// installer asks what to do with it:
//   Leave them where they are (the default) - nothing is touched, so nothing can break.
//   Move them to a folder the user chooses - each item is copied, then deleted from the old folder, and GAMCFGDIR and
//   the paths inside gam.cfg are changed to follow the items that moved.
// A silent install leaves the files alone unless it is given /OLDFILES=MOVE /OLDFILESDIR="<folder>".
const
  CFGDIR_VARIABLE = 'GAMCFGDIR';

var
  DataPage: TWizardPage;
  KeepRadio: TNewRadioButton;
  MoveRadio: TNewRadioButton;
  ItemsLabel: TNewStaticText;
  ItemsMemo: TNewMemo;
  InfoMemo: TNewMemo;
  DataDirEdit: TNewEdit;
  BrowseButton: TNewButton;
  MoveData: Boolean;       // True when the files in the old folder are to be moved
  DataDir: String;         // the folder they are moved to
  OldInstallDir: String;   // the old folder, kept from before the old GAM is uninstalled

// True when Name is a file or folder that comes with GAM itself (not one of the user's own files)
function IsProgramItem(Name: String): Boolean;
var
  L: String;
begin
  L := Lowercase(Name);
  Result := (L = 'gam.exe') or (L = 'lib') or (L = 'license') or (L = 'gamcommands.txt') or (L = 'gamupdate.txt') or
            (L = 'cacerts.pem') or (L = 'gam-setup.bat') or (Copy(L, 1, 5) = 'unins');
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

// True when there is an old install in the old default folder, GAM is going to a different folder
// and the old folder holds files that are not part of GAM
function NeedDataChoice(): Boolean;
var
  OldDir: String;
  Items: TStringList;
begin
  Result := False;
  OldDir := PreviousInstallDir();
  if not IsOldDefaultDir(OldDir) then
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

// Returns what is wrong with the folder chosen for the moved files, or '' when it is acceptable
function DataDirProblem(Dir, OldDir, NewDir: String): String;
begin
  Result := '';
  if (Length(Dir) < 4) or (Copy(Dir, 2, 2) <> ':\') or (Pos('"', Dir) > 0) then
    Result := 'Enter the full path of a folder on a local drive, for example D:\GAMData. The top of a drive and network paths are not allowed.'
  else if IsInsideDir(Dir, OldDir) then
    Result := 'The folder cannot be inside the old GAM folder (' + OldDir + ').'
  else if IsInsideDir(Dir, NewDir) or IsInsideDir(Dir, ExpandConstant('{autopf}')) or IsInsideDir(Dir, ExpandConstant('{commonpf}')) or
          IsInsideDir(Dir, ExpandConstant('{commonpf32}')) or IsInsideDir(Dir, ExpandConstant('{commonpf64}')) then
    Result := 'Program Files only lets administrators save files, but GAM and its users write to these folders. Choose a folder outside Program Files.';
end;

// The explanation shown for each choice
function ChoiceText(Moving: Boolean; OldDir, NewDir: String): String;
var
  S: String;
begin
  S := '';
  if not Moving then
  begin
    S := S + 'IF YOU LEAVE THEM WHERE THEY ARE (the safest choice)' + #13#10;
    S := S + '- Nothing is moved, so nothing can break. GAM itself goes to ' + NewDir + ' and ' + OldDir + ' is taken off the PATH.' + #13#10;
    S := S + '- Your files stay in ' + OldDir + '. Every signed-in user of this PC can change files in that folder. If it holds oauth2.txt, oauth2service.json or client_secrets.json, other users can read or replace them.' + #13#10;
    S := S + '- Scripts and scheduled tasks that start ' + OldDir + '\gam.exe by its full path stop working because gam.exe is no longer there. Ones that just run gam keep working.' + #13#10;
    S := S + '- GAMCFGDIR and gam.cfg keep pointing at the old folder and keep working.' + #13#10;
    S := S + '- You can run this setup again later, or move the files yourself and then change GAMCFGDIR and the config_dir, cache_dir and drive_dir settings.';
  end
  else
  begin
    S := S + 'IF YOU MOVE THEM TO THE FOLDER ABOVE' + #13#10;
    S := S + '- Each item in the list is copied there and then deleted from ' + OldDir + '. An item is skipped, and stays where it is, when the new folder already has one with the same name. Nothing is overwritten.' + #13#10;
    S := S + '- Moved files take the permissions of the new folder, so choose a folder only your GAM users can use.' + #13#10;
    S := S + '- GAMCFGDIR (computer setting and your own user setting) is changed when it pointed at a moved item, and so are the folder and file paths inside gam.cfg. A copy named gam.cfg.before-move is kept. Other users of this PC must change their own GAMCFGDIR.' + #13#10;
    S := S + '- NOT changed: batch, PowerShell, XML and other files that contain the old path, and scheduled tasks. Edit them, or they fail with path not found.' + #13#10;
    S := S + '- A folder that is in use (for example a command window open in GAMWork) cannot be removed and stays behind. Setup tells you what stayed.' + #13#10;
    S := S + '- Do not choose a folder under Program Files, or one that OneDrive syncs, because your credentials would be uploaded.' + #13#10;
    S := S + '- The file GAM-files-moved.txt in the new folder lists everything that was done.';
  end;
  Result := S;
end;

procedure ShowChoiceInfo();
begin
  InfoMemo.Text := ChoiceText(MoveRadio.Checked, PreviousInstallDir(), RemoveBackslashUnlessRoot(WizardDirValue()));
end;

procedure DataChoiceClick(Sender: TObject);
begin
  DataDirEdit.Enabled := MoveRadio.Checked;
  BrowseButton.Enabled := MoveRadio.Checked;
  ShowChoiceInfo();
end;

procedure DataBrowseClick(Sender: TObject);
var
  Dir: String;
begin
  Dir := DataDirEdit.Text;
  if BrowseForFolder('Choose the folder for your GAM files', Dir, True) then
    DataDirEdit.Text := Dir;
end;

procedure CreateDataPage();
var
  Surface: TWinControl;
  Wide: Integer;
begin
  DataPage := CreateCustomPage(wpSelectDir, 'Your files in the old GAM folder',
                               'GAM is moving to a new folder. Choose what happens to the files you keep in the old one.');
  Surface := DataPage.Surface;
  Wide := DataPage.SurfaceWidth;

  ItemsLabel := TNewStaticText.Create(DataPage);
  ItemsLabel.Parent := Surface;
  ItemsLabel.Left := 0;
  ItemsLabel.Top := 0;
  ItemsLabel.Width := Wide;
  ItemsLabel.AutoSize := False;
  ItemsLabel.WordWrap := True;
  ItemsLabel.Height := ScaleY(28);
  ItemsLabel.Caption := 'These items are in the old folder, but GAM did not install them:';

  ItemsMemo := TNewMemo.Create(DataPage);
  ItemsMemo.Parent := Surface;
  ItemsMemo.Left := 0;
  ItemsMemo.Top := ScaleY(30);
  ItemsMemo.Width := Wide;
  ItemsMemo.Height := ScaleY(60);
  ItemsMemo.ReadOnly := True;
  ItemsMemo.ScrollBars := ssVertical;

  KeepRadio := TNewRadioButton.Create(DataPage);
  KeepRadio.Parent := Surface;
  KeepRadio.Left := 0;
  KeepRadio.Top := ScaleY(96);
  KeepRadio.Width := Wide;
  KeepRadio.Height := ScaleY(17);
  KeepRadio.Caption := 'Leave them where they are (recommended)';
  KeepRadio.Checked := not MoveData;
  KeepRadio.OnClick := @DataChoiceClick;

  MoveRadio := TNewRadioButton.Create(DataPage);
  MoveRadio.Parent := Surface;
  MoveRadio.Left := 0;
  MoveRadio.Top := ScaleY(115);
  MoveRadio.Width := Wide;
  MoveRadio.Height := ScaleY(17);
  MoveRadio.Caption := 'Move them to this folder:';
  MoveRadio.Checked := MoveData;
  MoveRadio.OnClick := @DataChoiceClick;

  BrowseButton := TNewButton.Create(DataPage);
  BrowseButton.Parent := Surface;
  BrowseButton.Width := ScaleX(80);
  BrowseButton.Height := ScaleY(23);
  BrowseButton.Left := Wide - BrowseButton.Width;
  BrowseButton.Top := ScaleY(134);
  BrowseButton.Caption := 'Browse...';
  BrowseButton.OnClick := @DataBrowseClick;

  DataDirEdit := TNewEdit.Create(DataPage);
  DataDirEdit.Parent := Surface;
  DataDirEdit.Left := ScaleX(18);
  DataDirEdit.Top := ScaleY(135);
  DataDirEdit.Width := Wide - ScaleX(18) - BrowseButton.Width - ScaleX(8);
  if DataDir <> '' then
    DataDirEdit.Text := DataDir
  else
    // The profile of the person running setup, outside Program Files and outside the OneDrive folders
    DataDirEdit.Text := ExpandConstant('{%USERPROFILE}\GAM7Data');

  InfoMemo := TNewMemo.Create(DataPage);
  InfoMemo.Parent := Surface;
  InfoMemo.Left := 0;
  InfoMemo.Top := ScaleY(164);
  InfoMemo.Width := Wide;
  InfoMemo.Height := DataPage.SurfaceHeight - ScaleY(164);
  InfoMemo.ReadOnly := True;
  InfoMemo.ScrollBars := ssVertical;

  DataChoiceClick(nil);
end;

procedure InitializeWizard();
begin
  // A folder given on the command line with /DIR= is used as it is
  if (ExpandConstant('{param:DIR|}') = '') and IsOldDefaultDir(PreviousInstallDir()) then
    WizardForm.DirEdit.Text := ExpandConstant('{autopf}\GAM7');
  // Command line choices for the files in the old folder; the wizard shows them as the starting choice
  MoveData := CompareText(ExpandConstant('{param:OLDFILES|leave}'), 'move') = 0;
  DataDir := Trim(ExpandConstant('{param:OLDFILESDIR|}'));
  if DataDir <> '' then
    DataDir := RemoveBackslashUnlessRoot(DataDir);
  CreateDataPage();
end;

// Show the choice page only when there is something to choose about
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if PageID = DataPage.ID then
    Result := not NeedDataChoice();
end;

procedure CurPageChanged(CurPageID: Integer);
var
  Items: TStringList;
begin
  if CurPageID = DataPage.ID then
  begin
    // The list is read again each time the page is shown, so it matches the folder as it is now
    Items := TStringList.Create;
    try
      ListOldItems(PreviousInstallDir(), Items);
      ItemsMemo.Text := Items.Text;
    finally
      Items.Free;
    end;
    ShowChoiceInfo();
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Problem: String;
begin
  Result := True;
  // A silent install never shows this page; its choice comes only from /OLDFILES= and /OLDFILESDIR=
  if (CurPageID = DataPage.ID) and (not WizardSilent) then
  begin
    MoveData := MoveRadio.Checked;
    DataDir := RemoveBackslashUnlessRoot(Trim(DataDirEdit.Text));
    if MoveData then
    begin
      Problem := DataDirProblem(DataDir, PreviousInstallDir(), RemoveBackslashUnlessRoot(WizardDirValue()));
      if Problem <> '' then
      begin
        MsgBox(Problem, mbError, MB_OK);
        Result := False;
      end;
    end;
  end;
end;

// The last page before the install repeats the choice
function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo, MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := MemoDirInfo;
  if NeedDataChoice() then
  begin
    Result := Result + NewLine + NewLine + 'Your own files in ' + PreviousInstallDir() + ':' + NewLine;
    if MoveData and (DataDir <> '') then
      Result := Result + Space + 'Move them to ' + DataDir
    else
      Result := Result + Space + 'Leave them where they are';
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

// Returns where the old path ended up after the move, or '' when it did not move
function MapOldPath(Path, OldDir, NewDir: String; Moved: TStringList; AllMoved: Boolean): String;
var
  Whole, Rest, Top: String;
  P: Integer;
begin
  Result := '';
  if not IsInsideDir(Path, OldDir) then
    Exit;
  Whole := RemoveBackslashUnlessRoot(Path);
  Rest := Copy(Whole, Length(OldDir) + 2, Length(Whole));
  if Rest = '' then
  begin
    // The old folder itself: it only moved when everything in it moved
    if AllMoved then
      Result := NewDir;
    Exit;
  end;
  P := Pos('\', Rest);
  if P = 0 then
    Top := Rest
  else
    Top := Copy(Rest, 1, P - 1);
  if Moved.IndexOf(Top) >= 0 then
    Result := NewDir + '\' + Rest;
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
procedure FixConfigFile(CfgFile, OldDir, NewDir: String; Moved: TStringList; AllMoved: Boolean; Notes: TStringList);
var
  Raw: AnsiString;
  Text, NewText, FromPath, ToPath, FromSlash, ToSlash: String;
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
  for I := 0 to Moved.Count - 1 do
  begin
    FromPath := OldDir + '\' + Moved[I];
    ToPath := NewDir + '\' + Moved[I];
    NewText := ReplacePathNoCase(NewText, FromPath, ToPath, '\/"'';' + #13 + #10, Total);
    FromSlash := FromPath;
    ToSlash := ToPath;
    StringChangeEx(FromSlash, '\', '/', True);
    StringChangeEx(ToSlash, '\', '/', True);
    NewText := ReplacePathNoCase(NewText, FromSlash, ToSlash, '\/"'';' + #13 + #10, Total);
  end;
  if AllMoved then
  begin
    // A setting that names the old folder itself (for example config_dir) now means the new folder
    NewText := ReplacePathNoCase(NewText, OldDir, NewDir, '"'';' + #13 + #10, Total);
    FromSlash := OldDir;
    ToSlash := NewDir;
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
procedure FixCfgDirSetting(RootKey: Integer; SubKey, Scope, OldDir, NewDir: String; Moved: TStringList; AllMoved: Boolean;
                           CfgFiles, Notes: TStringList);
var
  Value, Mapped: String;
begin
  if not RegQueryStringValue(RootKey, SubKey, CFGDIR_VARIABLE, Value) then
    Exit;
  Value := RemoveBackslashUnlessRoot(Trim(Value));
  if Value = '' then
    Exit;
  Mapped := MapOldPath(Value, OldDir, NewDir, Moved, AllMoved);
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
    AddNote(Notes, CFGDIR_VARIABLE + ' (' + Scope + ') still points to ' + Value + ' because that item was not moved.')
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
  Items, Moved, Left, Notes, CfgFiles: TStringList;
  I, Status: Integer;
  AllMoved, NeedReport: Boolean;
  Name, Profile, Summary: String;
begin
  if (OldInstallDir = '') or (not MoveData) then
    Exit;
  Items := TStringList.Create;
  Moved := TStringList.Create;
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
    if not ForceDirectories(DataDir) then
    begin
      Log('Could not create ' + DataDir + '; the files stay in ' + OldInstallDir);
      if not WizardSilent then
        MsgBox('GAM is installed, but the folder ' + DataDir + ' could not be created, so your files were left in ' + OldInstallDir + '.', mbError, MB_OK);
      Exit;
    end;
    AddNote(Notes, 'GAM setup moved files from ' + OldInstallDir + ' to ' + DataDir + ' on ' + GetDateTimeString('mm/dd/yyyy hh:nn:ss', '-', ':'));
    AddNote(Notes, '');
    for I := 0 to Items.Count - 1 do
    begin
      Name := Items[I];
      Status := MoveOneItem(OldInstallDir, DataDir, Name);
      case Status of
        0: begin Moved.Add(Name); AddNote(Notes, 'Moved:     ' + Name); end;
        1: begin Left.Add(Name); AddNote(Notes, 'Left (a link, never followed): ' + Name); end;
        2: begin Left.Add(Name); AddNote(Notes, 'Left (the new folder already has one with this name): ' + Name); end;
        4: AddNote(Notes, 'Gone before it could be moved: ' + Name);
        5: begin Moved.Add(Name); AddNote(Notes, 'Moved, but the empty folder ' + Name + ' is still in the old folder (a program is using it); delete it later.'); end;
      else
        begin
          Left.Add(Name);
          AddNote(Notes, 'Left (could not be moved completely, it may be in use; check both folders): ' + Name);
        end;
      end;
    end;
    AllMoved := (Left.Count = 0);

    // GAMCFGDIR for the computer and for the person running setup, and the gam.cfg files that go with them
    FixCfgDirSetting(HKEY_LOCAL_MACHINE, ENVIRONMENT_KEY, 'computer', OldInstallDir, DataDir, Moved, AllMoved, CfgFiles, Notes);
    FixCfgDirSetting(HKEY_CURRENT_USER, 'Environment', 'user', OldInstallDir, DataDir, Moved, AllMoved, CfgFiles, Notes);
    Profile := ExpandConstant('{%USERPROFILE}');
    AddIfNew(CfgFiles, Profile + '\.gam\gam.cfg');
    AddIfNew(CfgFiles, DataDir + '\gam.cfg');
    for I := 0 to Moved.Count - 1 do
      AddIfNew(CfgFiles, DataDir + '\' + Moved[I] + '\gam.cfg');
    for I := 0 to CfgFiles.Count - 1 do
      FixConfigFile(CfgFiles[I], OldInstallDir, DataDir, Moved, AllMoved, Notes);

    AddNote(Notes, '');
    AddNote(Notes, 'NOT changed by setup: batch, PowerShell, XML and other files that contain ' + OldInstallDir + ', scheduled tasks,');
    AddNote(Notes, 'and the GAMCFGDIR setting of any other user of this computer. Look for the old path and edit it.');
    // The old folder goes away only when it is empty; RemoveDir never deletes a folder that has anything in it
    if RemoveDir(OldInstallDir) then
      AddNote(Notes, 'The old folder ' + OldInstallDir + ' was empty and was removed.');
    Notes.SaveToFile(DataDir + '\GAM-files-moved.txt');

    NeedReport := (Left.Count > 0);
    if not WizardSilent then
    begin
      Summary := IntToStr(Moved.Count) + ' item(s) were moved to ' + DataDir + '.';
      if NeedReport then
        Summary := Summary + #13#10#13#10 + IntToStr(Left.Count) + ' item(s) could not be moved and are still in ' + OldInstallDir + '.';
      Summary := Summary + #13#10#13#10 + 'Scripts and scheduled tasks that contain the old path are not changed. See GAM-files-moved.txt in the new folder.';
      MsgBox(Summary, mbInformation, MB_OK);
    end;
  finally
    CfgFiles.Free;
    Notes.Free;
    Left.Free;
    Moved.Free;
    Items.Free;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  OldDir, NewDir, Problem: String;
  Code: Integer;
begin
  Result := '';
  OldInstallDir := '';
  OldDir := PreviousInstallDir();
  NewDir := RemoveBackslashUnlessRoot(WizardDirValue());
  if IsOldDefaultDir(OldDir) and (CompareText(OldDir, NewDir) <> 0) then
  begin
    // Check the choice for the user's files before anything is changed. A silent install that asks to move files
    // but gives no folder leaves them alone.
    if MoveData then
    begin
      if DataDir = '' then
      begin
        Log('Moving the old files was asked for but no /OLDFILESDIR folder was given; they stay in ' + OldDir);
        MoveData := False;
      end
      else
      begin
        Problem := DataDirProblem(DataDir, OldDir, NewDir);
        if Problem <> '' then
        begin
          Result := Problem;
          Exit;
        end;
      end;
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
  if CurStep = ssPostInstall then
    MoveOldFiles();
end;
