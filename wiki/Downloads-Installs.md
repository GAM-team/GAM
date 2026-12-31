# Downloads-Installs-GAM7
You can download and install the current GAM7 release from the [GitHub Releases](https://github.com/GAM-team/GAM/releases/latest) page.
Choose one of the following:

## Executable, Automatic

* Executable Archive, Automatic, Linux/Mac OS/Google Cloud Shell/Raspberry Pi/ChromeOS
  - Start a terminal session and execute one of the following commands:
  - New install, default path `$HOME/bin`
    - `bash <(curl -s -S -L https://git.io/gam-install)`
  - New install, specify a path
    - `bash <(curl -s -S -L https://git.io/gam-install) -d <Path>`
  - Update to latest version, do not create project or authorizations, default path `$HOME/bin`
    - `bash <(curl -s -S -L https://git.io/gam-install) -l`
  - Update to latest version, do not create project or authorizations, specify a path
    - `bash <(curl -s -S -L https://git.io/gam-install) -l -d <Path>`

By default, a folder, `gam7`, is created in the default or specified path and the files are downloaded into that folder.
Add the `-s` option to the end of the above commands to suppress creating the `gam7` folder; the files are downloaded directly into the default or specified path.

If, when executing one of the above commands, you get an error message stating that Python is not installed,
go here [Python](https://www.python.org/downloads/) and download/install Python. When the installation is complete,
start a new terminal session and reissue the command from above.

## Executable, Manual

* Executable Archive, Manual, Linux/Google Cloud Shell
  - `gam-7.wx.yz-linux-x86_64-glibc2.35.tar.xz`
  - `gam-7.wx.yz-linux-x86_64-glibc2.39.tar.xz`
  - `gam-7.wx.yz-linux-x86_64-legacy.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Raspberry Pi/ChromeOS ARM devices
  - `gam-7.wx.yz-linux-arm64-glibc2.35.tar.xz`
  - `gam-7.wx.yz-linux-arm64-glibc2.39.tar.xz`
  - `gam-7.wx.yz-linux-arm64-legacy.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Mac OS versions Sonoma, Sequoia - M1/M2
  - `gam-7.wx.yz-macos14.8-arm64.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Mac OS versions Sequoia - M2/M3
  - `gam-7.wx.yz-macos15.7-arm64.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Mac OS, versions Sequoia, Tahoe - Intel
  - `gam-7.wx.yz-macos15.7-x86_64.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Mac OS versions Tahoe - M2/M3/M4
  - `gam-7.wx.yz-macos26.3-arm64.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Mac OS versions Tahoe - Intel
  - `gam-7.wx.yz-macos26.3-x86_64.tar.xz`
  - Download the archive, extract the contents into some directory.
  - Start a terminal session.

* Executable Archive, Manual, Windows 64 bit
  - `gam-7.wx.yz-windows-x86_64.zip`
  - Download the archive, extract the contents into some directory.
  - Start a Command Prompt/PowerShell session.

* Executable Installer, Manual, Windows 64 bit
  - `gam-7.wx.yz-windows-x86_64.exe`
  - Download the installer and run it.
  - Start a Command Prompt/PowerShell session.

* Executable Archive, Manual, Windows 11 ARM
  - `gam-7.wx.yz-windows-arm64.zip`
  - Download the archive, extract the contents into some directory.
  - Start a Command Prompt/PowerShell session.

* Executable Installer, Manual, Windows 11 ARM
  - `gam-7.wx.yz-windows-arm64.exe`
  - Download the installer and run it.
  - Start a Command Prompt/PowerShell session.

## Windows installer: upgrading from a GAM in C:\GAM7

The installer puts GAM in `C:\Program Files\GAM7`, where only administrators can change the program.
When it finds a GAM that was installed in `C:\GAM7` it uninstalls that one, removes `C:\GAM7` from the system Path and
installs the new one.

GAM is found by the installer's own record, then by a folder on the system Path that is named after GAM and holds
gam.exe (a zip or copied install), then in `C:\GAM7`. A zip install has no uninstaller, so its program files are removed
after the new GAM is installed. A silent upgrade moves it too, so change scripts that start `gam.exe` by its old full
path. A GAM that was installed in a folder you chose yourself is kept there unless you choose to move it.

### Keeping GAM in C:\GAM7

The installer asks whether to move to Program Files or keep `C:\GAM7`; on the command line, `/DIR="C:\GAM7"` keeps it.
A kept folder is hardened: only administrators can change the GAM program, your own files and folders there stay
writable by the account that ran setup, and only that account and administrators can read `oauth2.txt`,
`oauth2service.json` and `client_secrets.json`. GAM keeps these files in `%USERPROFILE%\.gam` by default. If yours are
in `C:\GAM7`, GAM then needs a Run as administrator window. `/HARDEN=NO` leaves the permissions alone.

The installer can also install for only the current user, without touching any of the above; see
[How to Install GAM7](How-to-Install-GAM7).

The uninstall removes only the files the old installer put there. Anything of yours that is in `C:\GAM7`, for example
GAMWork, GAMConfig, batch files or CSV files, is left alone unless you tell
the installer to move it. Every file and folder the installer did not put there is listed, and you choose for each item:

* Stay where it is (the default). Nothing is changed, so nothing breaks. The item stays in `C:\GAM7`, a folder every
  signed-in user of the computer can change, and scripts that start `C:\GAM7\gam.exe` by its full path stop working
  because gam.exe is no longer there; scripts that just run `gam` keep working.
* Move to the ProgramData folder (`C:\ProgramData\GAM7`). All users of the computer can read what is moved there,
  credentials included, and only administrators can add or change files there, so GAM run by a standard user cannot
  save anything there. The folder must be new or empty.
* Move to your LocalAppData folder (`%LOCALAPPDATA%\GAM7` of the user running the installer). By default only that user and
  administrators can use the files. Do not choose a folder that OneDrive syncs.

Both folders can be changed on the page. They cannot be under Program Files or inside `C:\GAM7`.

An item that moves is copied and then deleted from `C:\GAM7`; an item that already exists in the new folder is skipped
and nothing is overwritten. Moved files take the permissions of the new folder. The gam.cfg file itself never moves: it
stays in `C:\GAM7`, where GAM finds it through `GAMCFGDIR`, and only the paths inside it are changed. The folders that
gam.cfg names (GAMWork is `drive_dir`, GAMConfig is `config_dir`, and `cache_dir`, `input_dir` and so on) are changed
to each item's new place, and the original is kept next to it as gam.cfg.before-move. `GAMCFGDIR` keeps naming
`C:\GAM7` because gam.cfg stays there. If you move everything to different places, check that `config_dir` points to the
folder that now holds oauth2.txt, oauth2service.json and client_secrets.json. Not changed: batch or PowerShell files and scheduled tasks that contain the old path, and the
`GAMCFGDIR` of other users of the computer. A folder that is in use cannot be removed and stays behind. The file
GAM-files-moved.txt in each new folder lists what was done.

A silent install leaves the files alone unless it is told what to do:
```
gam-7.wx.yz-windows-x86_64.exe /VERYSILENT /OLDFILES=PROGRAMDATA
gam-7.wx.yz-windows-x86_64.exe /VERYSILENT /OLDFILES=MOVE /OLDFILESDIR="D:\GAMData"
gam-7.wx.yz-windows-x86_64.exe /VERYSILENT /OLDFILESDIR="D:\GAMData" /OLDFILESPLAN="GAMConfig=personal;GAMWork=programdata;notes.txt=stay"
```
`/OLDFILES=PROGRAMDATA` moves everything to the ProgramData folder, `/OLDFILES=MOVE` moves everything to the folder
given with `/OLDFILESDIR`, and `/OLDFILESPLAN` decides item by item (`stay`, `programdata` or `personal`, separated by
semicolons; items it does not name follow `/OLDFILES`, or stay; `personal` needs `/OLDFILESDIR`).

## Homebrew

* Homebrew, Linux/Mac OS
  - Start a terminal session and execute the following command:
    - `brew install gam`
  - Update to latest version
    - `brew upgrade gam`
  - Homebrew installs the `gam` command in its own path; the configuration directory defaults to `$HOME/.gam`.

## Source

* Source, all platforms
  - `Source code(zip)`
  - `Source code(tar.gz)`
  - Download the archive, extract the contents into some directory.
  - Start a terminal/Command Prompt/PowerShell session.
