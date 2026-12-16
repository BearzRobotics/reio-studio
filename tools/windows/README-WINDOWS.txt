RE_iO Studio for Windows (pre-release 0.0.2)
=============================================

A program to look up, compare and transcribe the sounds of the RE_iO script,
and a character map for the RE_iO Script font. It works offline.

START
  1. Unzip this whole folder somewhere you can write to (for example your
     Documents folder). Keep the files together: the .dll files and the
     "share", "lib" and "etc" folders must stay next to reio-studio.exe.
  2. Double-click reio-studio.exe.

  No installer, administrator rights or internet connection are needed. The
  program writes only to your user folders (%APPDATA%\reio-studio and
  %LOCALAPPDATA%\reio-studio) and to files you choose. Delete this folder to
  remove the program; your own files are not in it.

THE CHARACTERS TAB (character map)
  Open the "Characters" tab, search, select a glyph and press "Copy character".
  To see the glyphs in OTHER programs (Word, Notepad, ...) install the font:
  open the "fonts" folder, right-click REiO-Script.ttf and choose Install.
  The RE_iO Script font is MIT-licensed; you may install and share it.

HELP
  docs\user\getting-started.md and the other pages in docs\user are plain
  text; Notepad opens them. docs\windows.md says what has and has not been
  tested on Windows.

THIS IS A PRE-RELEASE
  It was built on Linux and tested only in one Windows 11 virtual machine. Please tell the
  maintainer what works and what does not: does the window open, do the
  RE_iO glyphs show in the Characters tab, do Open/Save dialogs work.
  Windows may show "unknown publisher" because the program is not signed.

LICENCES
  Program: GPL-2.0-or-later (LICENSE). Core library: LGPL-2.1-or-later with the
  Simple Library Usage exception (LICENSE.LGPL). Font and data: MIT
  (fonts\LICENSE). The GTK runtime and other libraries in this folder keep
  their own licences (licenses\runtime\) and are listed in NOTICE.
  Source code, and the exact versions and source locations of the bundled
  libraries: see NOTICE and docs\windows.md.
