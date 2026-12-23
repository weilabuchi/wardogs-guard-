' Launch a PowerShell script with NO console window at all.
' Usage: wscript.exe start-hidden.vbs "C:\path\to\watch-ace.ps1"
Option Explicit

Dim sh
If WScript.Arguments.Count < 1 Then WScript.Quit 2

Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & WScript.Arguments(0) & """", 0, False
WScript.Quit 0
