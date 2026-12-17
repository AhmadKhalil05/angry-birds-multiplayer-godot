"""Compatibility entry point for the native desktop packager."""
import runpy

if __name__ == "__main__":
    runpy.run_module("build_desktop", run_name="__main__")
