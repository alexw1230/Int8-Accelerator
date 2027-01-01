# makes the Vivado project, it uses the files of the repo directly, so nothing has to be copied or imported
# in the Tcl Console: source C:/path/to/repo/vivado/create_project.tcl
set root [file dirname [file dirname [file normalize [info script]]]]

create_project int8_accelerator $root/vivado/project -part xc7z020clg400-1
add_files -fileset sources_1 [glob $root/rtl/*/*.sv]
add_files -fileset sim_1 [concat [glob $root/tb/*.sv] [glob $root/tb/programs/*.mem] [glob $root/tb/sessions/*.mem]]
add_files -fileset constrs_1 [glob $root/vivado/pins/*.xdc]

set_property top board_top [get_filesets sources_1]
set_property top mm_core_tb [get_filesets sim_1]
set_property -name xsim.simulate.runtime -value all -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "the project is in $root/vivado/project"
