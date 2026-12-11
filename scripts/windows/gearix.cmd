@echo off
py -3.12 "%~dp0gearix.py" %*
exit /b %errorlevel%
