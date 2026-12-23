#!/usr/bin/env bash
# 回归 issue#4：交互菜单 EOF 必须以非 0 退出（ERROR 与 rc=0 不许同框）
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: python3 not available for pty test"
  exit 0
fi

# pty 驱动：只靠 waitpid 判退出（os.read 抛 EIO 不算挂死）
_drive() {
  python3 - "$ENTRY" "$1" <<'PY'
import os, pty, select, sys, time, signal
entry, script = sys.argv[1], sys.argv[2]
keys = [k.encode().decode('unicode_escape').encode('latin1') for k in script.split()] if script else []
PROMPT = '选择'.encode()
pid, fd = pty.fork()
if pid == 0:
    os.execv('/bin/bash', ['/bin/bash', '-c', entry])
out = b''; idx = 0; start = time.time()
def reap(grace):
    deadline = time.time() + grace
    while time.time() < deadline:
        wp, status = os.waitpid(pid, os.WNOHANG)
        if wp != 0:
            if hasattr(os, 'waitstatus_to_exitcode'):
                return os.waitstatus_to_exitcode(status)
            if os.WIFEXITED(status):
                return os.WEXITSTATUS(status)
            if os.WIFSIGNALED(status):
                return -os.WTERMSIG(status)
            return 1
        select.select([fd], [], [], 0.3)
    return None
while time.time() - start < 12:
    r, _, _ = select.select([fd], [], [], 0.3)
    if r:
        try: data = os.read(fd, 4096)
        except OSError: data = b''
        if data: out += data
    if idx < len(keys) and out.count(PROMPT) > idx:
        time.sleep(0.3)
        try: os.write(fd, keys[idx]); idx += 1
        except OSError: break
rc = reap(6) if idx >= len(keys) else None
if rc is not None:
    try: os.close(fd)
    except OSError: pass
    print('EXIT=%d' % rc); sys.exit(0)
try: os.kill(pid, signal.SIGKILL); os.waitpid(pid, 0)
except (ProcessLookupError, ChildProcessError): pass
try: os.close(fd)
except OSError: pass
print('HANG')
PY
}

# CASE: 主提示符 EOF → rc=1（打了 ERROR 就不能是成功退出）
result=$(_drive '\x04')
assert_eq "EXIT=1" "$result" "main-prompt EOF must exit 1"

# CASE: q 退出仍 rc=0（回归保护）
result=$(_drive 'q\n')
assert_eq "EXIT=0" "$result" "q must still exit 0"
