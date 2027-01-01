# checks the last build of the open project, does not build anything
# writes build_results.txt and a copy of the .bit file to vivado/build
set dir [file dirname [file normalize [info script]]]/build
file mkdir $dir
set run [get_runs impl_1]
if {[get_property PROGRESS $run] ne "100%"} {
    error "the build is not finished: synthesis is '[get_property STATUS [get_runs synth_1]]', implementation is '[get_property STATUS $run]'"
}

# it may be open already
if {[catch {open_run impl_1}]} {
    current_design impl_1
}

set part [get_property PART [current_project]]
set setup [get_property SLACK [get_timing_paths -setup]]
set hold [get_property SLACK [get_timing_paths -hold]]
set dsps [llength [get_cells -hierarchical -filter {REF_NAME == DSP48E1}]]
set brams [llength [get_cells -hierarchical -filter {REF_NAME =~ RAMB*}]]
set results [list \
    "RESULT $part: [expr {$setup >= 0 && $hold >= 0 ? "timing is met" : "TIMING IS NOT MET"}], setup slack $setup ns, hold slack $hold ns" \
    "RESULT DSPs $dsps, BRAMs $brams"]
file copy -force [get_property DIRECTORY $run]/board_top.bit $dir/board_top_$part.bit

set out [open $dir/build_results.txt w]
puts $out [join $results "\n"]
puts $out [report_clocks -return_string]
puts $out [report_timing -max_paths 5 -nworst 1 -return_string]
puts $out [report_utilization -return_string]
puts $out [report_utilization -hierarchical -return_string]
puts $out [report_drc -return_string]
puts $out [report_methodology -return_string]
close $out

puts "------------------------------------------------"
puts [join $results "\n"]
puts "bitstream in $dir/board_top_$part.bit"
puts "------------------------------------------------"
