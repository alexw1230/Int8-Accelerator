# test program for the branches: every compare, real loops, and what must not happen behind a taken branch
# starts with data in lines 0 to 7, line 5 is the only one with a 0 in word 0
# results go to lines 16 and up
# $30 counts steps that should happen (ends at 12), $31 counts steps that should not (ends at 0)

ADDI $1, $0, 5
ADDI $2, $0, 5
ADDI $3, $0, -1

# all four branches, taken and not taken
        BEQ $1, $2, beq_ok
        ADDI $31, $31, 1
beq_ok: ADDI $30, $30, 1
        BEQ $1, $3, wrong
        BNE $1, $3, bne_ok
        ADDI $31, $31, 1
bne_ok: ADDI $30, $30, 1
        BNE $1, $2, wrong
        BLT $3, $1, blt_ok      # -1 < 5
        ADDI $31, $31, 1
blt_ok: ADDI $30, $30, 1
        BLT $1, $2, wrong       # equal is not less
        BGE $1, $2, bge_ok      # but it is greater or equal
        ADDI $31, $31, 1
bge_ok: ADDI $30, $30, 1
        BGE $3, $1, wrong

# the shortcuts
        BGT $1, $3, bgt_ok
        ADDI $31, $31, 1
bgt_ok: ADDI $30, $30, 1
        BGT $1, $2, wrong
        BLE $1, $2, ble_ok
        ADDI $31, $31, 1
ble_ok: ADDI $30, $30, 1
        BLE $1, $3, wrong
        J count

wrong:  ADDI $31, $31, 100      # any branch that goes here is broken
        J done

# count down from 10, the compare gets $4 straight from the ADDI ahead of it
count:  ADDI $4, $0, 10
c_loop: ADDI $5, $5, 3          # $5 ends at 30
        ADDI $4, $4, -1
        BNE $4, $0, c_loop

# copy lines 0 to 7 to 16 to 23, 5 cycles a line
        ADDI $6, $0, 0
        ADDI $7, $0, 8
copy:   LD $8, 0($6)
        ST $8, 16($6)
        ADDI $6, $6, 1
        BLT $6, $7, copy

# find the first line with a 0 in word 0, the branch waits a cycle for the load
        ADDI $9, $0, -1
find:   ADDI $9, $9, 1
        LD $10, 0($9)
        BNE $10, $0, find       # $9 ends at 5

# the same with a multiply ahead of the branch, 3^k until it is over 200
        ADDI $11, $0, 1
        ADDI $12, $0, 200
power:  MLHCU $11, $11, 3
        BLT $11, $12, power     # $11 ends at 243

# a dot product, the accumulator is needed again 4 instructions later
        ADDI $13, $0, 4
dot:    ADDI $13, $13, -1
        LD $14, 0($13)
        SIMALS $15, $15, $14, $14
        BGT $13, $0, dot
        ST $15, 24($0)

# two loops in one another, 3 times 4
        ADDI $16, $0, 3
outer:  ADDI $17, $0, 4
inner:  ADDI $18, $18, 1        # $18 ends at 12
        ADDI $17, $17, -1
        BNE $17, $0, inner
        ADDI $16, $16, -1
        BNE $16, $0, outer

# whatever is right behind a taken branch must leave no trace
        ADDI $19, $0, 77
        J skip1
        ADDI $19, $0, 1         # write
skip1:  J skip2
        ST $19, 40($0)          # store, line 40 stays 0
skip2:  J skip3
        SIMALS $19, $19, $4, $4 # multiply
skip3:  J skip4
        LD $19, 0($0)           # load
skip4:  J skip5
        J wrong                 # another branch
skip5:  J skip6
        HALT
skip6:  ADDI $30, $30, 1        # still running

# branches right behind each other
        BEQ $1, $3, wrong
        BEQ $1, $2, chain1      # not taken, then taken
        ADDI $31, $31, 1
chain2: ADDI $30, $30, 1
        J chain3
chain1: J chain2                # a target that is a taken branch itself
        ADDI $31, $31, 1
chain3: J next                  # to the very next slot, nothing is skipped
next:   ADDI $30, $30, 1

# values that cross a taken branch
        ADDI $20, $1, 1
        J cross1
        ADDI $20, $0, 0
cross1: ADDI $20, $20, 1        # 7
        SIMALS $21, $0, $1, $1
        J cross2
        ADDI $21, $0, 0
cross2: SIMALS $21, $21, $1, $1 # 50, accumulator
        LD $22, 1($0)
        BNE $22, $0, cross3
        ADDI $22, $0, 0
cross3: ST $22, 25($0)
        BEQ $0, $0, cross4
        ST $0, 25($0)
cross4: LD $23, 25($0)          # line 1, not the store that was skipped
        ST $1, 26($0)
        BNE $1, $3, cross5
        ADDI $31, $31, 1
cross5: LD $24, 26($0)
        ADDI $30, $30, 1

# the compare gets its two sides from two different places
        ADDI $25, $0, 9
        NOP
        ADDI $26, $0, 9
        BNE $25, $26, wrong
        ADDI $25, $0, 4
        ADDI $26, $0, 3
        BGE $26, $25, wrong
        ADDI $30, $30, 1

# a loop that is only one branch and one instruction
        ADDI $27, $0, 6
tiny:   ADDI $27, $27, -1
        BGE $27, $0, tiny       # $27 ends at -1

done:   ADDI $30, $30, 1
        RDCNT $28, 3
        RDCNT $29, 4

# HALT is right behind a branch that is taken twice, so it must not stop anything the first two times
        ADDI $4, $0, 3
last:   ADDI $4, $4, -1
        BNE $4, $0, last
        HALT
