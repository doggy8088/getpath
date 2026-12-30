"""Exercise the actual Windows PowerShell and pwsh prompts in ConPTY."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from winpty import PtyProcess


script = r"""
$ErrorActionPreference = 'Stop'
$PROFILE = [pscustomobject]@{ CurrentUserAllHosts = "$PSScriptRoot\user.ps1" }
.\install.ps1 -InstallDir "$PSScriptRoot\bin"
$enabled = (Get-Alias gp).Definition -ne 'Get-ItemProperty'
if ($enabled -and (gp -n .) -cne $PWD.Path) { throw 'Alias returned the wrong path' }
[IO.File]::WriteAllText("$PSScriptRoot\result", $enabled.ToString())
"""

for answer in ("", "n", "y", "YES", None):
    with tempfile.TemporaryDirectory() as folder:
        home = Path(folder)
        test = home / "prompt.ps1"
        test.write_text(script, encoding="utf-8")
        cmd = [sys.argv[1], "-NoProfile", "-NoLogo", "-File", str(test)]
        if answer is None:
            # A pipe must not accidentally opt the caller into modifying a profile.
            run = subprocess.run(cmd, input=b"y\r\n", capture_output=True, timeout=20)
            assert run.returncode == 0 and b"[y/N]" not in run.stdout + run.stderr, run
        else:
            shell = PtyProcess.spawn(cmd, dimensions=(30, 200), env=dict(os.environ, TERM="dumb"))
            output = ""
            try:
                while "[y/N]" not in output:
                    output += shell.read()
                assert "Get-ItemProperty" in output, repr(output)
                shell.write(answer + "\r")
                while shell.isalive():
                    output += shell.read()
            except EOFError:
                pass
            finally:
                shell.close()
            assert "[y/N]" in output and (home / "result").exists(), repr(output)
        expected = answer in ("y", "YES")
        assert (home / "bin/getpath.ps1").is_file()
        assert (home / "user.ps1").is_file() == expected
        assert (home / "result").read_text() == str(expected)
        print("Windows prompt passed:", repr(answer))
