' Launches apply.ps1 without a console window flash
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""C:\Tools\GpuTune\apply.ps1"" -DelaySeconds 15", 0, False
