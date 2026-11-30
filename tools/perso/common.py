"""Active l'extension MPFB dans Blender (lien vers le dossier donné par MPFB_SRC) et donne accès à ses services."""
import bpy, sys, os, importlib

def boot():
    ext = bpy.utils.user_resource('EXTENSIONS', path="user_default", create=True)
    dst = os.path.join(ext, "mpfb")
    if not os.path.exists(dst):
        os.symlink(os.environ["MPFB_SRC"], dst)
    bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")

def dyn(pkg, key):
    for amod in list(sys.modules):
        if amod.endswith(pkg):
            return getattr(importlib.import_module(amod), key)
    raise ValueError(pkg)
