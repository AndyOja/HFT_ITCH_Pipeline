# Synthesis script for HFT FPGA Order Book
# Generates resource utilization report

# Set target part (Artix-7 35T)
set part "xc7a35tcpg236-1"

# Read all RTL files
read_verilog ../rtl/timestamp_counter.v
read_verilog ../rtl/message_replay.v
read_verilog ../rtl/itch_parser.v
read_verilog ../rtl/order_book_l10.v
read_verilog ../rtl/tb_full_pipeline.v

# Set top module
set_property top tb_full_pipeline [current_fileset]

# Run synthesis
synth_design -top tb_full_pipeline -part $part

# Generate reports
report_utilization -file ../reports/utilization.txt
report_timing_summary -file ../reports/timing_summary.txt

# Print summary to console
puts "\n=========================================="
puts "SYNTHESIS COMPLETE"
puts "=========================================="
puts "Reports generated in reports/ directory:"
puts "  - utilization.txt"
puts "  - timing_summary.txt"
puts "=========================================="

# Show quick summary
report_utilization
