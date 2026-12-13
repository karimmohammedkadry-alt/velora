@echo off
setlocal
cd /d "%~dp0Dashboard"
if not exist node_modules (
  echo Installing dashboard dependencies...
  call npm install
  if errorlevel 1 exit /b 1
)
echo Starting VELORA local workspace at http://localhost:3000
start "VELORA" http://localhost:3000
call npm run dev
