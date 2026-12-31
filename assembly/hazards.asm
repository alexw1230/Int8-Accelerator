# test program for the 5 stage pipeline, every stall and forward the old programs miss
# every result stays in its own register so nothing gets hidden by a later write
# stall = waits a cycle for a multiply, acc = accumulator forwarded from WB into MEM

# same start values as main
# $1 = word1 0000_0030, word0 0001_0007
# $2 = word1 0000_0102, word0 FFFE_0005
# $3 = word1 0000_0009, word0 0004_0003
LI $1, 0, 0x0007
LI $1, 1, 0x0001
LI $1, 2, 0x0030
LI $2, 0, 0x0005
LI $2, 1, 0xFFFE
LI $2, 2, 0x0102
LI $3, 0, 0x0003
LI $3, 1, 0x0004
LI $3, 2, 0x0009

# accumulator chains, no stalls
SIMALS $4, $1, $2, $3
SIMALS $4, $4, $2, $3   # acc
SIMAHS $4, $4, $2, $3   # acc, three in a row
SLMALS $5, $1, $2, $3
SLMSLS $5, $5, $3, $1   # acc, 64 bit
SIMALS $6, $1, $2, $3
NOP
SIMALS $7, $6, $2, $3   # one further behind, normal forward from WB

# the next instruction needs the multiply result in EX, one stall each
SIMALS $8, $1, $2, $3
SIMALS $9, $1, $8, $3   # stall, rs2
SIMALS $10, $1, $2, $3
SIMALS $11, $1, $2, $10 # stall, rs3
MLHU $12, $1, $3
AU $13, $12, $2         # stall, rs1 of an ALU op
MLHU $14, $1, $3
MLHU $15, $14, $2       # stall, rs1 of MLHU is not an accumulator
SIMALS $16, $1, $2, $3
SIMALS $17, $16, $16, $3 # stall, accumulator and rs2 at once

# ALU results into the multiply sources
AU $18, $1, $2
SIMALS $19, $1, $18, $3 # rs2 from MEM
AU $20, $1, $3
SIMALS $21, $1, $2, $20 # rs3 from MEM
AU $22, $2, $3
NOP
SIMALS $23, $1, $2, $22 # rs3 from WB
AU $24, $1, $1
SIMALS $24, $24, $2, $3 # accumulator from an ALU op, normal forward from MEM

# two writes to one register, the newest must win
SIMALS $25, $1, $2, $3
SIMALS $25, $2, $2, $3
SIMALS $26, $25, $2, $3 # acc from the second one

# a multiply into $0 is dropped, so no stall and no forward
SIMALS $0, $1, $2, $3
AU $27, $0, $1          # $27 = $1
SIMALS $0, $1, $2, $3
SIMALS $28, $0, $2, $3  # accumulator is 0

# sources from two places in one instruction
AU $29, $1, $2
AU $30, $2, $3
SIMALS $31, $30, $29, $3 # rs1 from MEM, rs2 from WB
