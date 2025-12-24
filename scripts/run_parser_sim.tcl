# ==============================================================================
# Vivado TCL Script: Run Parser Simulation
# Description: Simulates complete pipeline: replay → parser
# Usage: vivado -mode batch -source scripts/run_parser_sim.tcl
# ==============================================================================

# Create simulation project
create_project -force sim_parser ./sim_build -part xc7a35tcpg236-1

# Add source files
add_files -fileset sources_1 {
    rtl/timestamp_counter.v
    rtl/message_replay.v
    rtl/itch_parser.v
}

# Add simulation files
add_files -fileset sim_1 {
    sim/tb_parser.v
}

# Set testbench as top
set_property top tb_parser [get_filesets sim_1]

# Run simulation
launch_simulation

# Run for sufficient time
run 10us

# Print results
puts "\n========================================="
puts "Simulation Complete"
puts "=========================================\n"
puts "Check the transcript above for test results."
puts "Waveform saved to: sim_build/sim_parser.sim/sim_1/behav/xsim/tb_parser.vcd"
puts "\nTo view waveforms, open Vivado GUI and add signals.\n"

# Close simulation
close_sim -force

# Exit Vivado
exit