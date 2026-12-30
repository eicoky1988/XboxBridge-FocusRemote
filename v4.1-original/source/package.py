#!/usr/bin/env python3
"""Compatibility entry point for verifying the original 4.1 package."""
import runpy
from pathlib import Path

runpy.run_path(str(Path(__file__).resolve().parents[2] / "package.py"), run_name="__main__")
