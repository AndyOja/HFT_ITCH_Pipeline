# ==============================================================================
# Vivado TCL Script: Run Parser Simulation (GUI Mode with Waveforms)
# Description: Simulates parser and opens waveform viewer
# Usage: vivado -source scripts/run_parser_sim_gui.tcl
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

# Launch simulation (GUI mode - keeps window open)
launch_simulation

# Add key signals to waveform viewer
add_wave {{/tb_parser/clk}}
add_wave {{/tb_parser/rst_n}}
add_wave -divider "Message Replay"
add_wave {{/tb_parser/replay_data}}
add_wave {{/tb_parser/replay_valid}}
add_wave {{/tb_parser/replay_msg_count}}
add_wave -divider "Parser State"
add_wave {{/tb_parser/parser_inst/state}}
add_wave {{/tb_parser/parser_inst/byte_count}}
add_wave {{/tb_parser/parser_inst/current_msg_type}}
add_wave -divider "Parsed Output"
add_wave {{/tb_parser/msg_type}}
add_wave {{/tb_parser/order_id}}
add_wave {{/tb_parser/shares}}
add_wave {{/tb_parser/price}}
add_wave {{/tb_parser/buy_sell}}
add_wave {{/tb_parser/msg_valid}}
add_wave -divider "Statistics"
add_wave {{/tb_parser/parser_msg_count}}
add_wave {{/tb_parser/parser_error_count}}

# Configure waveform display
configure wave -namecolwidth 200
configure wave -valuecolwidth 100
configure wave -timelineunits ns

# Run simulation
puts "\n========================================="
puts "Running simulation for 10us..."
puts "=========================================\n"
run 10us

# Zoom to fit all signals
wave zoom full

puts "\n========================================="
puts "Simulation Complete"
puts "=========================================\n"
puts "Waveform window is now open."
puts "You can zoom, pan, and inspect signals."
puts "\nPress Ctrl+C in this terminal when done viewing.\n"

# Keep Vivado open so you can view waveforms
# (Don't call exit)
