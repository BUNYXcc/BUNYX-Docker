"""Run as steam inside the trial image, without mounting the game volume."""
import ctypes as c
import os
from pathlib import Path
import subprocess
import sys


class IOVec(c.Structure):
    _fields_ = [("base", c.c_void_p), ("length", c.c_size_t)]


def check_self_read():
    # GH1 samples UObject indices with this syscall on the calling process.
    source = c.c_uint32(37)
    target = c.c_uint32()
    remote = IOVec(c.addressof(source), c.sizeof(source))
    local = IOVec(c.addressof(target), c.sizeof(target))
    read = c.CDLL(None, use_errno=True).process_vm_readv
    read.argtypes = [c.c_int, c.POINTER(IOVec), c.c_ulong, c.POINTER(IOVec), c.c_ulong, c.c_ulong]
    read.restype = c.c_ssize_t
    count = read(os.getpid(), c.byref(local), 1, c.byref(remote), 1, 0)
    if count != c.sizeof(source) or target.value != source.value:
        error = c.get_errno()
        sys.exit(f"GH1 self-read failed ({count} bytes, errno {error}: {os.strerror(error)}). Stay on vanilla.")


def main():
    base = Path("ue4ss")
    library = base / "libUE4SS.so"
    result = subprocess.run(["ldd", "-r", library], capture_output=True, text=True)
    report = result.stdout + result.stderr
    print(report, flush=True)
    if result.returncode or "not found" in report or "undefined symbol" in report:
        sys.exit("Unresolved loader dependency")
    for name in ("UE4SS-settings.ini", "MemberVariableLayout.ini", "Mods/mods.txt"):
        if not os.access(base / name, os.R_OK):
            sys.exit(f"Unreadable loader file: {name}")
    check_self_read()
    print("Loader dependencies and self-read passed. Game hooks still need live verification.")


if __name__ == "__main__":
    main()
