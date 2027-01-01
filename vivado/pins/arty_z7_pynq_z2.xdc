# pins for the Arty Z7-20 and the PYNQ-Z2, both have the same ones here
# their USB serial port goes to the ARM chip, so this needs a USB serial adapter with 3.3 V signals on the first Pmod
# a Pmod USBUART fits right into the top row, with loose wires go by the names below

set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports clk_in]; # 125 MHz
create_clock -period 8.000 -name clk_in [get_ports clk_in]
set_property -dict {PACKAGE_PIN D19 IOSTANDARD LVCMOS33} [get_ports btn_rst]; # BTN0

set_property -dict {PACKAGE_PIN Y16 IOSTANDARD LVCMOS33} [get_ports uart_rx_in]; # pin 3, TXD of the adapter
set_property -dict {PACKAGE_PIN Y19 IOSTANDARD LVCMOS33} [get_ports uart_tx_out]; # pin 2, RXD of the adapter

set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports led_alive]; # LED0
set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports led_running]; # LED1
set_property -dict {PACKAGE_PIN N16 IOSTANDARD LVCMOS33} [get_ports led_done]; # LED2

# the serial port, the button and the LEDs have nothing to do with our clock, so there is no timing to meet
set_false_path -from [get_ports {btn_rst uart_rx_in}]
set_false_path -to [get_ports {uart_tx_out led_alive led_running led_done}]
