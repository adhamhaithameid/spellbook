"""Terminal test target: logs the raw bytes a drop produces. Usage: terminal.py <log> [bracketed]"""
import os, sys, termios, tty
log, bracketed = sys.argv[1], len(sys.argv) > 2
fd = sys.stdin.fileno()
old = termios.tcgetattr(fd)
tty.setraw(fd)
if bracketed:
    os.write(1, b"\x1b[?2004h")
os.write(1, b"READY - press q to quit")
try:
    while (data := os.read(fd, 4096)) != b"q":
        with open(log, "a") as f:
            f.write(repr(data) + "\n")
finally:
    os.write(1, b"\x1b[?2004l")
    termios.tcsetattr(fd, termios.TCSADRAIN, old)
