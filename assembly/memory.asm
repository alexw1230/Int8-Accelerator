# test program for the data memory: LD, ST, ADDI, RDCNT and every way they can depend on each other
# starts with data in lines 0 to 6, line 4 holds the number 3 and line 5 the number 40
# results go to lines 16 and up

ADDI $1, $0, 0          # where the data starts
ADDI $2, $0, 16         # where the results go

# load, use, store
LD $3, 0($1)
LD $4, 1($1)
AU $5, $3, $4           # stall, $4 is still being loaded
ST $5, 0($2)            # ALU result forwarded from MEM

# copying memory, no stalls
LD $6, 2($1)
ST $6, 1($2)            # line forwarded from WB into MEM
LD $7, 3($1)
ST $7, 2($2)

# saving a multiply, no stalls
SIMALS $8, $0, $3, $4
ST $8, 3($2)            # line forwarded from WB into MEM
SIMALS $9, $5, $3, $4
NOP
ST $9, 4($2)            # one further behind, normal forward

# a load right behind a store
ST $3, 5($2)
LD $10, 5($2)           # same line, dmem still has the old one
AU $11, $10, $10        # stall
SIMAHS $12, $0, $3, $4
ST $12, 6($2)
LD $13, 6($2)           # multiply to store to load, nothing stalls
ST $4, 7($2)
LD $14, 0($2)           # different line, must not be forwarded
ST $3, 8($2)
ST $4, 8($2)
LD $15, 8($2)           # two stores to one line, the newest counts
ST $6, 9($2)
NOP
LD $16, 9($2)           # one further behind, dmem has it by now

# addresses that come from somewhere
LD $17, 4($1)
LD $18, 0($17)          # stall, the address is being loaded, reads line 3
ADDI $19, $1, 5
LD $20, -2($19)         # negative offset, line 3 again
LD $21, 5($1)
ST $3, 0($21)           # stall, writes line 40
LD $22, 5($1)
ST $22, 1($22)          # stall, address and value are the same register, writes line 41

# $0, accumulators and the top of the memory
LD $0, 0($1)            # dropped
AU $23, $0, $3          # no stall, $23 = $3
LD $24, 6($1)
SIMALS $24, $24, $3, $4 # no stall, the loaded value is only the accumulator
ADDI $25, $3, -1        # words 1 to 3 are cleared
ST $3, -1($0)           # wraps to line 1023
LD $26, -1($0)

# counters
RDCNT $27, 0
RDCNT $28, 0            # one cycle later
RDCNT $29, 1
RDCNT $30, 2
SFWU $31, $27, $28      # $31 = 1
