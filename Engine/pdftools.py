"""The text and the properties of a PDF: through poppler when it is installed, otherwise through the app's
own helper (OCRTool), which reads them with macOS and prints them in the same form."""
import shutil
import subprocess
from pathlib import Path

from config import OCR_TOOL


def _run(tool: str, options: list, flag: str, path: str | Path, timeout: float) -> str:
    command = [tool, *options] if shutil.which(tool) else [OCR_TOOL, flag]
    if command[0] is None:
        raise FileNotFoundError(f"{tool} is not installed and the app's PDF helper was not given")
    out = subprocess.run([*command, str(path)] + (["-"] if command[0] == "pdftotext" else []),
                         capture_output=True, timeout=timeout, check=False)
    return out.stdout.decode("utf-8", errors="replace")


def text(path: str | Path, timeout: float) -> str:
    """The text of every page, a form feed after each."""
    return _run("pdftotext", ["-q", "-enc", "UTF-8"], "--text", path, timeout)


def info(path: str | Path, timeout: float) -> str:
    """Lines of "Title: …", "Author: …" and "Pages: n"."""
    return _run("pdfinfo", ["-enc", "UTF-8"], "--info", path, timeout)
