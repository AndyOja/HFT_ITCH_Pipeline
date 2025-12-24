# ==============================================================================
# Vivado TCL Script: Run Full Pipeline Simulation
# Description: Simulates complete HFT pipeline: replay → parser → order book
# Usage: vivado -mode batch -source scripts/run_full_pipeline_sim.tcl
# ==============================================================================

# Create simulation project
create_project -force sim_full_pipeline ./sim_build -part xc7a35tcpg236-1

# Add source files
add_files -fileset sources_1 {
    rtl/timestamp_counter.v
    rtl/message_replay.v
    rtl/itch_parser.v
    rtl/order_book_l10.v
}

# Add simulation files
add_files -fileset sim_1 {
    sim/tb_full_pipeline.v
}

# Set testbench as top
set_property top tb_full_pipeline [get_filesets sim_1]

# Run simulation
launch_simulation

# Run for sufficient time
run 20us

# Print results
puts "\n========================================="
puts "Simulation Complete"
puts "=========================================\n"
puts "Check the transcript above for test results."
puts "Waveform saved to: sim_build/sim_full_pipeline.sim/sim_1/behav/xsim/tb_full_pipeline.vcd"
puts "\nTo view waveforms, open Vivado GUI and add signals.\n"

# Close simulation
close_sim -force

# Exit Vivado
exit
