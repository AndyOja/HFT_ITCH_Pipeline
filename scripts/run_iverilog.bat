@echo off
REM ==============================================================================
REM Icarus Verilog Simulation Script
REM Description: Compile and run parser testbench using Icarus Verilog
REM Usage: run_iverilog.bat
REM ==============================================================================

echo.
echo ========================================
echo Compiling with Icarus Verilog
echo ========================================
echo.

cd ..

REM Compile all Verilog files
iverilog -o sim_parser.vvp ^
    rtl/timestamp_counter.v ^
    rtl/message_replay.v ^
    rtl/itch_parser.v ^
    sim/tb_parser.v

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo ✗ Compilation failed!
    pause
    exit /b 1
)

echo.
echo ========================================
echo Running Simulation
echo ========================================
echo.

REM Run simulation
vvp sim_parser.vvp

echo.
echo ========================================
echo Done!
echo ========================================
echo.
echo Waveform saved to: tb_parser.vcd
echo To view: gtkwave tb_parser.vcd
echo.

pause
