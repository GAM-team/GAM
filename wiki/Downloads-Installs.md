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
installs the new one. To keep GAM in `C:\GAM7`, run the installer with `/DIR="C:\GAM7"`.

The uninstall removes only the files the old installer put there. Anything of yours that is in `C:\GAM7`, for example
GAMWork, GAMConfig, oauth2.txt, oauth2service.json, gam.cfg, batch files or CSV files, is left alone unless you tell
the installer to move it. When there are such files the installer shows a page that lists them and asks:

* Leave them where they are (the default). Nothing is changed, so nothing breaks. The files stay in `C:\GAM7`, a
  folder every signed-in user of the computer can change, and scripts that start `C:\GAM7\gam.exe` by its full path
  stop working because gam.exe is no longer there; scripts that just run `gam` keep working.
* Move them to a folder you choose (the page suggests a folder in your user profile). Each item is copied there and
  then deleted from `C:\GAM7`; an item that already exists in the new folder is skipped and nothing is overwritten.
  Moved files take the permissions of the new folder. The installer changes `GAMCFGDIR` (for the computer and for the
  user running the installer) and the folder and file paths in gam.cfg to follow the move; the original gam.cfg is
  kept as gam.cfg.before-move. It does not change batch or PowerShell files and scheduled tasks that contain the old
  path, or the `GAMCFGDIR` of other users of the computer. A folder that is in use cannot be removed and stays behind.
  The file GAM-files-moved.txt in the new folder lists what was done.
  Do not choose a folder under Program Files, which only administrators can write to, or one that OneDrive syncs.

A silent install leaves the files alone unless it is given both switches:
```
gam-7.wx.yz-windows-x86_64.exe /VERYSILENT /OLDFILES=MOVE /OLDFILESDIR="D:\GAMData"
```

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
