@echo off
REM ==============================================================================
REM Batch Script: Run Phase 1 Simulation
REM Description: Wrapper to launch Vivado simulation easily
REM Usage: run_sim.bat
REM ==============================================================================

echo.
echo ========================================
echo Running Phase 1 Simulation
echo ========================================
echo.

cd ..

REM Run Vivado in batch mode with TCL script
vivado -mode batch -source scripts\run_phase1_sim.tcl

echo.
echo ========================================
echo Done!
echo ========================================
echo.

pause
