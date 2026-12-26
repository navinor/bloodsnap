"""An app that behaves badly until it is killed. Usage: rude.py keyboard|pointer|paste|shortcut [KEY ...]
It holds the keyboard, the pointer or shortcuts for itself, Print Screen if none is named, or asks for the copied picture and never reads it."""
import ctypes
import sys
import time

x = ctypes.CDLL("libX11.so.6")
x.XOpenDisplay.restype = ctypes.c_void_p
for f in (x.XDefaultRootWindow, x.XCreateSimpleWindow, x.XInternAtom, x.XStringToKeysym):
    f.restype = ctypes.c_ulong
d = ctypes.c_void_p(x.XOpenDisplay(None))
root = ctypes.c_ulong(x.XDefaultRootWindow(d))
if sys.argv[1] == "keyboard":
    failed = x.XGrabKeyboard(d, root, 0, 1, 1, ctypes.c_ulong(0))
elif sys.argv[1] == "pointer":
    failed = x.XGrabPointer(d, root, 0, 0, 1, 1, ctypes.c_ulong(0), ctypes.c_ulong(0), ctypes.c_ulong(0))
elif sys.argv[1] == "shortcut":
    # GNOME and Cinnamon grab their shortcuts this way.
    xi = ctypes.CDLL("libXi.so.6")
    xi.XIQueryVersion(d, ctypes.byref(ctypes.c_int(2)), ctypes.byref(ctypes.c_int(2)))
    mask = (ctypes.c_uint64 * 2)(1 | 1 << 32, ctypes.cast(ctypes.c_char_p(b"\x04"), ctypes.c_void_p).value)
    failed = 0
    for name in sys.argv[2:] or ["Print"]:
        key = x.XKeysymToKeycode(d, ctypes.c_ulong(x.XStringToKeysym(name.encode())))
        failed += xi.XIGrabKeycode(d, 1, key, root, 1, 1, 0, mask, 1, (ctypes.c_int * 2)(0, 0))
else:
    window = ctypes.c_ulong(x.XCreateSimpleWindow(d, root, 0, 0, 1, 1, 0, ctypes.c_ulong(0), ctypes.c_ulong(0)))
    selection, kind, into = (ctypes.c_ulong(x.XInternAtom(d, name, 0)) for name in (b"CLIPBOARD", b"image/png", b"RUDE"))
    failed = not x.XConvertSelection(d, selection, kind, into, window, ctypes.c_ulong(0))
x.XSync(d, 0)
if failed:
    sys.exit("refused")
print("ready", flush=True)
time.sleep(60)
