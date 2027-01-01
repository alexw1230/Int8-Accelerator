#!/bin/bash
# runs every testbench with Verilator (5.020 or newer) and every Python test
# bash run_tests.sh              everything
# bash run_tests.sh uart_rx_tb   only the ones you name
cd "$(dirname "$0")" || exit 1
root=$PWD
run=$root/build/run
mkdir -p "$run"
cp tb/programs/*.mem tb/sessions/*.mem "$run"
packages=$(ls rtl/*/*_pkg.sv)
modules=$(ls rtl/*/*.sv | grep -v _pkg.sv)
failed=0

check() { # name, log
    if grep -q "ALL PASSED" "$2"; then
        echo "PASS $1  $(grep "ALL PASSED" "$2")"
    else
        echo "FAIL $1, see $2"
        failed=1
    fi
}

for tb in ${@:-$(basename -s .sv tb/*_tb.sv)}; do
    log=$root/build/$tb.log
    verilator --binary --timing -Wno-fatal -Wno-lint --top-module "$tb" --Mdir "build/$tb" \
        $packages $modules tb/verilator/mmcm_stub.sv "tb/$tb.sv" > "$log" 2>&1 &&
        (cd "$run" && "$root/build/$tb/V$tb") >> "$log" 2>&1
    check "$tb" "$log"
done

if [ $# -eq 0 ]; then
    for test in tools/test_*.py; do
        log=$root/build/$(basename -s .py "$test").log
        python3 "$test" > "$log" 2>&1
        check "$(basename "$test")" "$log"
    done
fi
exit $failed