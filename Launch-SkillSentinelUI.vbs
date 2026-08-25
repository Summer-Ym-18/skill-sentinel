Option Explicit
Dim shell, fileSystem, projectRoot, commandLine
Set shell = CreateObject("WScript.Shell")
Set fileSystem = CreateObject("Scripting.FileSystemObject")
projectRoot = fileSystem.GetParentFolderName(WScript.ScriptFullName)
commandLine = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & projectRoot & "\scripts\Start-SkillSentinelUI.ps1"""
shell.Run commandLine, 0, False
