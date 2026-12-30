"""Run `blender -b ...` command lines on the `bpy` wheel, for machines without the Blender app.

scripts/setup_blender.sh installs this as `blender`, so the documented commands work unchanged:
  blender -b assets/<name>/<name>.blend --python assets/export_glb.py -- --out <file>.glb

It covers background use only: open a file, run scripts or expressions in order, pass on what
follows `--`. There is no window, so blender-mcp and viewport operators (sculpt brush strokes,
`look`) need the real app. Unlike the app, a script that raises exits with status 1.
"""
import os
import sys
import traceback

USAGE = ("usage: blender -b [file.blend] [--factory-startup] [--python FILE | --python-expr CODE]... "
         "[-- script args]\n       blender --version")


def fail(msg):
    print(f"blender (headless bpy): {msg}\n{USAGE}", file=sys.stderr)
    sys.exit(2)


def main():
    args = sys.argv[1:]
    own = args[:args.index("--")] if "--" in args else args
    background, steps = False, []
    it = iter(own)
    for a in it:
        if a in ("-b", "--background"):
            background = True
        elif a in ("-v", "--version"):
            steps.append(("version", None))
            background = True
        elif a == "--factory-startup":
            steps.append(("factory", None))
        elif a in ("-P", "--python", "--python-expr"):
            value = next(it, None)
            if value is None:
                fail(f"{a} needs a value")
            steps.append(("expr" if a == "--python-expr" else "script", value))
        elif a.startswith("-"):
            fail(f"option {a} is not supported")
        else:
            steps.append(("open", a))
    if not background:
        fail("only background mode (-b) is available; there is no window")

    import bpy

    sys.argv = ["blender", *args]  # scripts look for "--" in sys.argv, as in the app
    for kind, value in steps:
        if kind == "version":
            print(f"Blender {bpy.app.version_string} (headless bpy module)")
        elif kind == "factory":
            bpy.ops.wm.read_factory_settings()
        elif kind == "open":
            if not os.path.isfile(value):
                fail(f"no such file: {value}")
            bpy.ops.wm.open_mainfile(filepath=os.path.abspath(value))
        else:
            scope = {"__name__": "__main__", "__builtins__": __builtins__}
            if kind == "script":
                scope["__file__"] = os.path.abspath(value)
                with open(value, encoding="utf-8") as f:
                    code = compile(f.read(), scope["__file__"], "exec")
            else:
                code = compile(value, "<python-expr>", "exec")
            exec(code, scope)


if __name__ == "__main__":
    status = 0
    try:
        main()
    except SystemExit as e:
        if isinstance(e.code, str):
            print(e.code, file=sys.stderr)
        status = e.code if isinstance(e.code, int) else int(e.code is not None)
    except BaseException:
        traceback.print_exc()
        status = 1
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(status)  # skip bpy's interpreter teardown; it can crash after the work is done
