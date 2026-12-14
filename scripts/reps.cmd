@echo off
rem Repetition study (second run): 28 windows, agent levels L1 and L4, three runs each.
rem Uses config\experiment_reps.yaml, so data goes to data_reps\ and results to results_reps\;
rem the published campaign in data\ and results\ is not touched.
rem Start in the background with:  powershell -ExecutionPolicy Bypass -File scripts\start.ps1 reps
cd /d "%~dp0.."
set LAMBDA_RCA_CONFIG=config\experiment_reps.yaml
rem take the API key from the user settings (setx), not from a possibly older inherited value
for /f "tokens=2,*" %%a in ('reg query HKCU\Environment /v ANTHROPIC_API_KEY 2^>nul ^| find "ANTHROPIC_API_KEY"') do set "ANTHROPIC_API_KEY=%%b"
".venv\Scripts\lambda-rca.exe" campaign --levels L1,L4 --reps 3
