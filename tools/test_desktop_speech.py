"""Check the platform speech player before testing the streamed Coach queue."""
import ctypes
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

from godot_runtime import resolve_godot

ROOT = Path(__file__).resolve().parents[1]


def check_wave():
    """Check offline synthesis separately when a Windows VM lacks audio outputs."""
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "speech.wav"
        ps = """
        $ErrorActionPreference = 'Stop'
        Add-Type -AssemblyName System.Speech
        $speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
        try {
            $speaker.SetOutputToWaveFile($env:VOICE_WAV)
            $speaker.Speak('Three birds left. Aim low!')
        } finally { $speaker.Dispose() }
        """
        subprocess.run(["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", ps],
                       env=dict(os.environ, VOICE_WAV=str(wav)), check=True, timeout=25)
        with wave.open(str(wav)) as f:
            duration = f.getnframes() / f.getframerate()
            pcm = f.readframes(f.getnframes())
            if f.getsampwidth() != 2 or duration < 0.5 or max(memoryview(pcm).cast("h")) < 100:
                raise RuntimeError("Speech synthesis returned missing or silent audio")
            return duration


def main():
    win = sys.platform == "win32"
    if not win and sys.platform != "darwin":
        raise SystemExit("Run the native player check on Windows or macOS.")
    driver = "windows" if win else "macos"
    env = dict(os.environ, AB_AI_DISABLED="1")
    env.pop("AB_NO_SYSTEM_VOICE", None)
    if win:
        env["PATH"] = str(ROOT / ".godot/windows-support") + os.pathsep + env["PATH"]
    cmd = [resolve_godot(), "--display-driver", driver, "--rendering-driver", "dummy",
           "--resolution", "320x180", "--audio-driver", "Dummy", "--path", str(ROOT),
           "res://debug/DesktopSpeechCheck.tscn"]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=50, env=env)
    output = result.stdout + result.stderr
    print(output)
    status = next((s for s in output.splitlines() if s.startswith("SPEECH ")), "")
    if "SCRIPT ERROR" in output or not status:
        raise RuntimeError(output[-420:])
    if win and status.startswith(("SPEECH NO_OUTPUT", "SPEECH SKIP")):
        endpoints = ctypes.windll.winmm.waveOutGetNumDevs()
        if endpoints == 0:
            seconds = check_wave()
            print(f"::notice title=Windows voice::{status}. No playback devices. "
                  f"Offline synthesis verified in a {seconds:.2f}s WAV. Playback untested.")
            return
        raise RuntimeError(f"{status} with {endpoints} available Windows playback devices")
    if result.returncode or not status.startswith("SPEECH PASS"):
        raise RuntimeError(status + " " + output[-320:])
    print("::notice title=Desktop speech::" + status)


if __name__ == "__main__":
    try:
        main()
    except (subprocess.SubprocessError, RuntimeError, OSError, wave.Error) as exc:
        print("::error title=Desktop speech::" + str(exc).replace("\n", " ")[:600])
        raise SystemExit(1)
