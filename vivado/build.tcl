# builds the bitstream for a board with the open project, and checks the timing
# the .bit file and build_results.txt end up in vivado/build
set board zynq

# part, clock on the board, pins
set boards {
    zynq        {xc7z020clg400-1    125000000 arty_z7_pynq_z2.xdc}
    basys3      {xc7a35tcpg236-1    100000000 basys3.xdc}
    arty_a7_35  {xc7a35ticsg324-1L  100000000 arty_a7.xdc}
    arty_a7_100 {xc7a100tcsg324-1   100000000 arty_a7.xdc}
}
lassign [dict get $boards $board] part clk_hz pins
set dir [file dirname [file normalize [info script]]]

if {[get_property PART [current_project]] ne $part} {
    set_property PART $part [current_project]
}

# only the pins of this board
foreach file [get_files -quiet *.xdc] {
    set_property IS_ENABLED [expr {[file tail $file] eq $pins}] $file
}

set_property top board_top [get_filesets sources_1]
set_property generic "BOARD_CLK_HZ=$clk_hz" [get_filesets sources_1]
update_compile_order -fileset sources_1

foreach run {synth_1 impl_1} {
    catch {reset_run $run}
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
# this can end with an error even if the build went well, check_build.tcl looks at the build itself
catch {wait_on_run impl_1}
source $dir/check_build.tcl
