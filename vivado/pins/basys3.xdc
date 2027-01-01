# pins for the Basys 3, the serial port is the USB port it is programmed with

set_property -dict {PACKAGE_PIN W5 IOSTANDARD LVCMOS33} [get_ports clk_in]; # 100 MHz
create_clock -period 10.000 -name clk_in [get_ports clk_in]
set_property -dict {PACKAGE_PIN U18 IOSTANDARD LVCMOS33} [get_ports btn_rst]; # middle button

set_property -dict {PACKAGE_PIN B18 IOSTANDARD LVCMOS33} [get_ports uart_rx_in]; # RsRx
set_property -dict {PACKAGE_PIN A18 IOSTANDARD LVCMOS33} [get_ports uart_tx_out]; # RsTx

set_property -dict {PACKAGE_PIN U16 IOSTANDARD LVCMOS33} [get_ports led_alive]; # LD0
set_property -dict {PACKAGE_PIN E19 IOSTANDARD LVCMOS33} [get_ports led_running]; # LD1
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVCMOS33} [get_ports led_done]; # LD2

# the serial port, the button and the LEDs have nothing to do with our clock, so there is no timing to meet
set_false_path -from [get_ports {btn_rst uart_rx_in}]
set_false_path -to [get_ports {uart_tx_out led_alive led_running led_done}]

# how the configuration pins are powered
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
