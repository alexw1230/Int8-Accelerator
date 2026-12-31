"""Assembler for the 5 stage processor.

python asm.py prog.asm              writes prog.mem next to it
python asm.py prog.asm out.mem      writes out.mem
python asm.py prog.asm --ta         the TA's syntax: LI $rd, imm, idx and SIMALW style names

A HALT is added at the end if the program does not end with one.
Addresses are written offset($base): LD $3, 4($2) and ST $3, 4($2), one address is one 128 bit line.
Branches go to a label, written loop: on its own line or in front of an instruction.
"""
import argparse
import re
import sys
from pathlib import Path

# operand: (lowest bit, smallest value, biggest value), registers are written $0 to $31
OPERANDS = {
    "rd": (0, 0, 31), "rs1": (5, 0, 31), "rs2": (10, 0, 31), "rs3": (15, 0, 31),
    "const": (10, 0, 31), "idx": (21, 0, 7), "imm16": (5, -32768, 65535),
    "imm15": (10, -16384, 16383), "store_imm": (0, -16384, 16383), "label": (0, -16384, 16383), "counter": (10, 0, 4), "word": (20, 0, 3),
}

# field widths, only used for the underscores in the output
LI = (7, 1, 3, 16, 5)
R4 = (7, 2, 3, 5, 5, 5, 5)
R3 = (7, 2, 8, 5, 5, 5)
IMM = (7, 15, 5, 5)
STORE = (7, 10, 5, 5, 5)  # and branches
DOT = (7, 5, 5, 5, 5, 5)
NONE = (7, 25)

# name: (fixed bits, operands in the order they are written, field widths)
OPS = {"LI": (0, ("rd", "idx", "imm16"), LI), "HALT": (0x7F << 25, (), NONE)}
for op, name in enumerate("SIMALS SIMAHS SIMSLS SIMSHS SLMALS SLMAHS SLMSLS SLMSHS".split()):
    OPS[name] = (2 << 23 | op << 20, ("rd", "rs1", "rs2", "rs3"), R4)
for op, name in enumerate("NOP ABSDB AU CNT1W AHS AND BCW MAXWS MINWS MLHU MLHCU OR CNTLZ ROTW SFWU SFHS".split()):
    OPS[name] = (3 << 23 | op << 15, ("rd", "rs1", "rs2"), R3)
for name in ("CNT1W", "BCW", "CNTLZ"):
    OPS[name] = (OPS[name][0], ("rd", "rs1"), R3)
OPS["MLHCU"] = (OPS["MLHCU"][0], ("rd", "rs1", "const"), R3)
OPS["NOP"] = (OPS["NOP"][0], (), R3)
OPS["ADDI"] = (0x01 << 25, ("rd", "rs1", "imm15"), IMM)
OPS["LD"] = (0x02 << 25, ("rd", "imm15", "rs1"), IMM)
OPS["ST"] = (0x03 << 25, ("rs2", "store_imm", "rs1"), STORE)
for op, name in enumerate("BEQ BNE BLT BGE".split(), 4):
    OPS[name] = (op << 25, ("rs1", "rs2", "label"), STORE)
OPS["J"] = (OPS["BEQ"][0], ("label",), STORE)  # $0 == $0
OPS["BGT"] = (OPS["BLT"][0], ("rs2", "rs1", "label"), STORE)  # a > b is b < a
OPS["BLE"] = (OPS["BGE"][0], ("rs2", "rs1", "label"), STORE)
OPS["RDCNT"] = (0x0A << 25, ("rd", "counter"), IMM)
OPS["DP4S"] = (0x08 << 25, ("rd", "rs1", "rs2", "rs3"), DOT)
OPS["DP4SB"] = (0x09 << 25, ("rd", "rs1", "rs2", "rs3", "word"), DOT)  # word of rs3 that everything uses

TA_OPS = {**OPS, "LI": (0, ("rd", "imm16", "idx"), LI)}
TA_OPS.update({name[:-1] + "W": OPS[name] for name in OPS if OPS[name][2] is R4})


class AsmError(Exception):
    pass


def operand(kind, text):
    """value of one operand, already shifted into place"""
    low, smallest, biggest = OPERANDS[kind]
    is_reg = kind[0] == "r"
    if is_reg != text.startswith("$"):
        raise AsmError(f"expected {'a register like $5' if is_reg else 'a number'}, got '{text}'")
    try:
        value = int(text.lstrip("$"), 0)
    except ValueError:
        raise AsmError(f"'{text}' is not a number")
    if not smallest <= value <= biggest:
        raise AsmError(f"'{text}' does not fit, {kind} goes from {smallest} to {biggest}")
    if kind in ("store_imm", "label"):  # split around rs2
        return (value >> 5 & 0x3FF) << 15 | value & 0x1F
    return (value & (0x7FFF if kind == "imm15" else 0xFFFF)) << low


def encode(line, ops, slot, labels):
    """one instruction to (32bit word, field widths)"""
    name, *args = re.split(r"[,\s]+", line)
    name = name.upper()
    if name in ("LD", "ST") and len(args) == 2:  # 4($2) is two operands
        address = re.fullmatch(r"(.+)\((.+)\)", args.pop())
        if not address:
            raise AsmError(f"{name} needs an address like 4($2)")
        args += address.groups()
    if name not in ops:
        raise AsmError(f"unknown instruction '{name}'")
    word, kinds, widths = ops[name]
    if name == "NOP" and len(args) == 1:
        kinds = ("rd",)  # NOP $30 is allowed, the register does nothing
    if len(args) != len(kinds):
        raise AsmError(f"{name} takes {len(kinds)} operands ({', '.join(kinds)}), got {len(args)}")
    for kind, arg in zip(kinds, args):
        if kind == "label":  # the offset counts from the branch itself
            if arg not in labels:
                raise AsmError(f"there is no label '{arg}'")
            arg = str(labels[arg] - slot)
        word |= operand(kind, arg)
    return word, widths


def assemble(source, ta=False):
    """whole program to a list of (word, field widths, text), reports every bad line at once"""
    lines, labels, errors = [], {}, []
    # first pass, take the labels off and give every instruction its slot
    for number, line in enumerate(source.splitlines(), 1):
        text = line.split("#")[0].strip()
        while label := re.match(r"([A-Za-z_]\w*):\s*", text):
            if label[1] in labels:
                errors.append(f"line {number}: label '{label[1]}' is already used")
            labels[label[1]] = len(lines)
            text = text[label.end():]
        if text:
            lines.append((number, text))
    # a label behind the last instruction needs a HALT to point to as well
    if not lines or lines[-1][1].upper() != "HALT" or len(lines) in labels.values():
        lines.append((0, "HALT"))

    # second pass
    program = []
    for slot, (number, text) in enumerate(lines):
        try:
            word, widths = encode(text, TA_OPS if ta else OPS, slot, labels)
        except AsmError as error:
            errors.append(f"line {number}: {error}")
            continue
        names = "".join(f"{name}: " for name in labels if labels[name] == slot)
        program.append((word, widths, names + text + ("" if number else " (added)")))
    if errors:
        raise AsmError("\n".join(errors))
    return program


def mem_line(slot, word, widths, text):
    """binary with underscores between the fields, then the slot and the instruction"""
    bits, fields = f"{word:032b}", []
    for width in widths:
        fields.append(bits[:width])
        bits = bits[width:]
    return f"{'_'.join(fields)} // {slot:02d}: {text}\n"


def main():
    parser = argparse.ArgumentParser(description="Assembler for the 5 stage processor")
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path, nargs="?")
    parser.add_argument("--ta", action="store_true", help="use the TA's syntax")
    args = parser.parse_args()
    output = args.output or args.source.with_suffix(".mem")
    try:
        program = assemble(args.source.read_text(), args.ta)
    except AsmError as error:
        sys.exit(f"{args.source} was not assembled\n{error}")
    output.write_text("".join(mem_line(slot, *entry) for slot, entry in enumerate(program)))
    print(f"{output}: {len(program)} instructions")


if __name__ == "__main__":
    main()
