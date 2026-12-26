#!/usr/bin/env python3
"""Make the TEXT_FILE for retrocade_overlay.v.

Writes 40 32-bit words (text bytes 0x00-0x9F) in $readmemh format:
  0x00-0x1F status line, 0x20/0x40/0x60 debug lines 0-2, 0x80-0x9F labels.

Example:
  python make_text_hex.py -o overlay_text.hex \
      --line0 "C64Nano v2.9.14 $(git rev-parse --short HEAD)" \
      --labels "SD,LD,RS,PL,SR,D8,D9,C1,C2,TP,IE,K1,K2,J1,J2,OS"
"""
import argparse


def field(text, width):
    b = text.encode("ascii", "replace")[:width]
    return b + b" " * (width - len(b))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-o", "--output", required=True)
    ap.add_argument("--status", default="")
    ap.add_argument("--line0", default="")
    ap.add_argument("--line1", default="")
    ap.add_argument("--line2", default="")
    ap.add_argument("--labels", default="", help="up to 16 comma-separated 2-character labels, bit 0 first")
    a = ap.parse_args()

    labels = [s.strip() for s in a.labels.split(",")] if a.labels else []
    labels += [""] * (16 - len(labels))
    data = (field(a.status, 32) + field(a.line0, 32) + field(a.line1, 32) +
            field(a.line2, 32) + b"".join(field(l, 2) for l in labels[:16]))
    assert len(data) == 160
    with open(a.output, "w") as f:
        for i in range(0, 160, 4):
            w = data[i] | data[i + 1] << 8 | data[i + 2] << 16 | data[i + 3] << 24
            f.write("%08x\n" % w)


if __name__ == "__main__":
    main()
