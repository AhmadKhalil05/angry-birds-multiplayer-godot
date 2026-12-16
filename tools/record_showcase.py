"""Record real gameplay, live local Coach text and an ENet duel on a display."""
import os
from pathlib import Path
import re
import subprocess
import sys
import time
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "builds"
TEMP = ROOT / ".godot" / "movie"
ENGINE = os.environ["GODOT_BIN"]
FPS = 30
ROOM = TEMP / "room"
ANSWER = TEMP / "answer.txt"
LOGS = {}


def start(role):
    env = dict(os.environ, AB_NO_SYSTEM_VOICE="1", AB_AI_CPU="1", AB_AI_DISABLED="0" if role == "coach" else "1",
               SHOWCASE_ROLE=role, SHOWCASE_ROOM=str(ROOM), SHOWCASE_REPLY=str(ANSWER))
    cmd = [ENGINE, "--path", str(ROOT)]
    if role == "guest":
        cmd += ["--headless", "--max-fps", "60"]
    else:
        cmd += ["--resolution", "1280x720", "--disable-vsync", "--rendering-method", "gl_compatibility",
                "--rendering-driver", "opengl3", "--fixed-fps", str(FPS),
                "--write-movie", str(TEMP / (role + ".avi"))]
    cmd.append("res://debug/Showcase.tscn")
    path = TEMP / (role + ".log")
    LOGS[role] = path
    with path.open("wb") as f:
        return subprocess.Popen(cmd, cwd=ROOT, env=env, stdout=f, stderr=subprocess.STDOUT)


def log(role):
    return LOGS[role].read_text(errors="replace")


def record(role):
    proc = start(role)
    guest = None
    try:
        if role == "host":
            limit = time.monotonic() + 45
            while not ROOM.exists() and time.monotonic() < limit and proc.poll() is None:
                time.sleep(0.08)
            if not ROOM.exists():
                raise RuntimeError("Host room did not open")
            guest = start("guest")
        code = proc.wait(timeout=275)
        if code or "RECORDED " + role not in log(role) or "SCRIPT ERROR" in log(role):
            raise RuntimeError("Recording failed on " + role)
        if guest and ("DUEL_SHOT host" not in log(role) or "DUEL_SHOT guest" not in log("guest")):
            raise RuntimeError("Missing a shot on one of the two ENet peers")
        for line in log(role).splitlines():
            if "_FRAME " in line or "DUEL_" in line:
                print(line)
    finally:
        for child in (proc, guest):
            if child and child.poll() is None:
                child.terminate()
                try:
                    child.wait(4)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


def frame(role, name):
    return int(re.search(name + r"_FRAME (\d+)", log(role))[1]) / FPS


def voiceover():
    # The movie driver captures game buses only. Render the exact recorded
    # local response on a separate OS speech track instead of recording a mic.
    wav = TEMP / "coach.wav"
    text = ANSWER.read_text().strip()
    if not text:
        raise RuntimeError("No model reply")
    piper = Path(os.environ.get("NARRATOR", "missing"))
    if piper.is_file():
        result = subprocess.run([sys.executable,"-m","piper","-m",str(piper),"-f",str(wav)],input=text,text=True)
        if result.returncode:
            wav.unlink(missing_ok=True)
    if not wav.is_file():
        subprocess.run(["espeak-ng","-v","en-us","-s","166","-w",str(wav),"--stdin"],input=text,text=True,check=True)
    with wave.open(str(wav)) as source:
        length = source.getnframes()/source.getframerate()
    print("Recorded text", text[:350], "duration", length)
    return wav, length


def ff(*args):
    subprocess.run(["ffmpeg","-v","error","-y",*map(str,args)],check=True,timeout=190)


def duration(file):
    return float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration",
                                          "-of","csv=p=0",file],text=True).strip())


def edit():
    wav,length = voiceover()
    voice = frame("coach","VOICE")
    play = frame("coach","PLAY")
    lobby = frame("host","LOBBY")
    match = frame("host","MATCH")
    # Keep the text on screen for the entire spoken line, even for a long answer.
    late_start = max(0.05,voice-2.65)
    pieces = [
        ("intro",0.16,None),
        ("coach",late_start,min(play-0.72,voice+length+0.65)),
        ("coach",play-0.4,None),
        ("host",max(0,lobby-0.25),min(match-0.04,lobby+2.3)),
        ("host",match,None),
    ]
    clips = []
    for n,(role,start,end) in enumerate(pieces):
        file = TEMP / (role+".avi")
        span = (end or duration(file))-start
        clip = TEMP / f"clip-{n}.mp4"
        inputs = ["-ss",start,"-i",file]
        base = "[0:a]aresample=48000,aformat=channel_layouts=stereo,volume=1.45"
        visual = "fps=30,scale=1280:720:flags=lanczos,setsar=1"
        if n==1:
            inputs += ["-i", wav]
            delay = int((voice-late_start)*1000)
            base += (f",volume=0.36[bed];[1:a]aresample=48000,aformat=channel_layouts=stereo,"
                     f"adelay={delay}:all=1[voice];[bed][voice]amix=inputs=2:normalize=0:duration=longest")
            visual += ",tpad=stop_mode=clone:stop_duration=35"
            span = voice-late_start+length+0.45
        if n in [0,1,3]:
            visual += ",fade=in:d=0.2"
        if n in [0,2,4]:
            visual += f",fade=out:st={span-0.28}:d=0.27"
        mix = base + f",alimiter=limit=0.94:latency=1,apad,afade=t=in:d=0.065,afade=t=out:st={span-0.15}:d=0.14[out]"
        ff(*inputs,"-t",span,"-filter_complex",mix,"-map","0:v:0","-map","[out]","-vf",visual,
           "-c:v","libx264","-threads","3","-pix_fmt","yuv420p","-preset","veryfast","-crf","17",
           "-c:a","aac","-b:a","192k","-ar",48000,clip)
        clips.append(clip)
    manifest = TEMP / "film.txt"
    manifest.write_text("".join(f"file '{p.name}'\n" for p in clips))
    film = OUT / "FortressCup-Demo.mp4"
    ff("-f","concat","-safe","0","-i",manifest,"-c","copy","-movflags","+faststart",film)
    if duration(film) < 25:
        raise RuntimeError("Film incomplete")
    print("Finished",film,duration(film))


if __name__ == "__main__":
    TEMP.mkdir(parents=True,exist_ok=True)
    OUT.mkdir(exist_ok=True)
    ROOM.unlink(missing_ok=True)
    ANSWER.unlink(missing_ok=True)
    try:
        for scene in ["intro","host","coach"]:
            record(scene)
        edit()
    except Exception as exc:
        print("::error title=Movie::"+str(exc)[:750])
        for name in LOGS:
            details = [x for x in log(name).splitlines() if "ERROR" in x or "DUEL_" in x or "_FRAME" in x]
            print("::error title="+name+"::"+" | ".join(details[-6:])[:700])
        raise
