#!/usr/bin/env python3
"""Run a command in a pseudo-terminal and answer its prompt (default: the numbered menu; override with PTY_PROMPT regex)."""
import os, pty, sys, select, re
choice, cmd = sys.argv[1], sys.argv[2:]
prompt = re.compile(os.environ.get("PTY_PROMPT", r"Choose \[").encode())
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
out, sent = b"", False
while True:
    r, _, _ = select.select([fd], [], [], 30)
    if not r: break
    try: data = os.read(fd, 4096)
    except OSError: break
    if not data: break
    out += data
    if not sent and prompt.search(out):
        os.write(fd, (choice + "\n").encode()); sent = True
_, status = os.waitpid(pid, 0)
sys.stdout.write(out.decode(errors="replace"))
sys.exit(os.WEXITSTATUS(status) if os.WIFEXITED(status) else 1)
