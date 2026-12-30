"""Answer real terminal prompts in an isolated home directory."""
import os
import pty
import select
import subprocess
import tempfile
import time
from pathlib import Path


def reply(command, home, answer):
    master, slave = pty.openpty()
    env = dict(os.environ, HOME=str(home), TERM="dumb")
    process = subprocess.Popen(command, stdin=slave, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, env=env)
    os.close(slave)
    try:
        transcript = b""
        deadline = time.monotonic() + 15
        while b"[y/N]" not in transcript:
            if not select.select([process.stdout], [], [], max(0, deadline - time.monotonic()))[0]:
                raise TimeoutError(transcript)
            chunk = os.read(process.stdout.fileno(), 4096)
            assert chunk, transcript
            transcript += chunk
        assert b"gp" in transcript
        os.write(master, answer.encode() + b"\r")
        transcript += process.communicate(timeout=15)[0]
        assert process.returncode == 0, transcript
        return transcript
    finally:
        os.close(master)
        if process.poll() is None:
            process.kill()
            process.wait()


for answer in ("", "n", "y", "YES"):
    accepted = answer.lower() in ("y", "yes")
    with tempfile.TemporaryDirectory() as folder:
        home = Path(folder)
        reply(["sh", "install.sh"], home, answer)
        gp = home / ".local/bin/gp"
        assert (home / ".local/bin/getpath").is_file()
        assert gp.is_symlink() == accepted
        if accepted:
            result = subprocess.check_output([gp, "-n", "."], text=True)
            assert result == str(Path.cwd()) + "\n"

        reply(["make", "install", f"BIN_DIR={home}/make bin"], home, answer)
        assert (home / "make bin/getpath").is_file()
        assert (home / "make bin/gp").is_symlink() == accepted

        script = """
        $ErrorActionPreference = 'Stop'
        $PROFILE = [pscustomobject]@{ CurrentUserAllHosts = "$HOME/profile.ps1" }
        ./install.ps1 -InstallDir "$HOME/bin"
        """
        transcript = reply(["pwsh", "-NoLogo", "-NoProfile", "-Command", script], home, answer)
        assert b"Get-ItemProperty" in transcript
        assert (home / "bin/getpath.ps1").is_file()
        assert (home / "profile.ps1").is_file() == accepted
        print("Prompt choices passed for sh and PowerShell:", repr(answer))
