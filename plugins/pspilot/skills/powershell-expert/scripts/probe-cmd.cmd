@echo off
setlocal
echo shell=cmd
ver
cd
chcp
if defined PATH echo path_set=yes
if not defined PATH echo path_set=no
for %%N in (git.exe python.exe java.exe docker.exe curl.exe grep.exe sed.exe awk.exe pwsh.exe powershell.exe bash.exe wsl.exe) do (
    "%SystemRoot%\System32\where.exe" /q %%N
    if errorlevel 1 (echo command_%%N=unavailable) else (echo command_%%N=present)
)
endlocal
