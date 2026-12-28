"""What a helper program prints, no more of it than fits: a book made to unfold without end must not fill memory."""
import subprocess
import threading

# No book's text is this long. What is past it is not read.
MAX_OUTPUT_BYTES = 100_000_000


def output(command: list, timeout: float, *, check: bool) -> bytes:
    """What command prints, or its first MAX_OUTPUT_BYTES: then the command is stopped.

    TimeoutExpired when it takes longer than timeout. With check, CalledProcessError when it fails."""
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
        late = threading.Event()

        def stop() -> None:
            late.set()
            process.kill()

        clock = threading.Timer(timeout, stop)
        clock.start()
        try:
            said = process.stdout.read(MAX_OUTPUT_BYTES)
            is_cut = len(said) == MAX_OUTPUT_BYTES
            if is_cut:
                process.kill()
            status = process.wait()
        except BaseException:
            process.kill()  # a stop of the engine takes its helper with it
            raise
        finally:
            clock.cancel()
    if late.is_set():
        raise subprocess.TimeoutExpired(command, timeout, output=said)
    if check and status and not is_cut:
        raise subprocess.CalledProcessError(status, command)
    return said
