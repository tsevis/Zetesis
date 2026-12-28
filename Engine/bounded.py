"""What a helper program prints, no more of it than fits: a book made to unfold without end must not fill memory."""
import os
import signal
import subprocess
import threading
from contextlib import suppress

# No book's text is this long. What is past it is not read.
MAX_OUTPUT_BYTES = 100_000_000

_lock = threading.Lock()
_running: set[subprocess.Popen] = set()
_stopping = threading.Event()


class Stopped(BaseException):
    """The engine is stopping: what was read so far is not the book. No error of the book's, so nothing records it."""


def output(command: list, timeout: float, *, check: bool) -> bytes:
    """What command prints, or its first MAX_OUTPUT_BYTES: then the command is stopped.

    TimeoutExpired when it takes longer than timeout. With check, CalledProcessError when it fails."""
    late = threading.Event()
    # In a group of its own: it may be a script, and what that started holds the pipe after it.
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True) as process:

        def expire() -> None:
            late.set()
            _kill(process)

        clock = threading.Timer(timeout, expire)
        try:
            with _lock:
                _running.add(process)
            if _stopping.is_set():
                raise Stopped
            clock.start()
            said = process.stdout.read(MAX_OUTPUT_BYTES)
            is_cut = len(said) == MAX_OUTPUT_BYTES
            if is_cut:
                _kill(process)
            status = process.wait()
        except BaseException:
            _kill(process)
            raise
        finally:
            clock.cancel()
            with _lock:
                _running.discard(process)
    if _stopping.is_set():
        raise Stopped
    if late.is_set():
        raise subprocess.TimeoutExpired(command, timeout, output=said)
    if check and status and not is_cut:
        raise subprocess.CalledProcessError(status, command)
    return said


def stop() -> None:
    """Ends every helper that runs, in whichever thread, and starts no other: the engine is about to exit."""
    _stopping.set()
    with _lock:
        running = list(_running)
    for process in running:
        _kill(process)


def _kill(process: subprocess.Popen) -> None:
    with suppress(ProcessLookupError, PermissionError):  # it has ended by itself
        os.killpg(process.pid, signal.SIGKILL)
