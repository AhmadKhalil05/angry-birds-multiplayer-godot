"""Capture both ends of a real cup, or the menu and two live Coach replies."""
from pathlib import Path
import os
import subprocess
import sys
import time
import json

root = Path(__file__).resolve().parents[1]
out = root / "builds/tour"
out.mkdir(exist_ok=True, parents=True)
room = out / "room"
interview = sys.argv[1]=="interview"
roles = ["host", "guest"] if sys.argv[1] == "duel" else (["coach"] if interview else ["coach", "intro"])
prefix = "answer-late" if interview else "answer"
processes = {}

def capture(role):
    env = dict(os.environ, AB_AI_DISABLED="0" if role=="coach" else "1", AB_AI_CPU="1",
               AB_NO_SYSTEM_VOICE="1", SHOWCASE_ROLE=role, SHOWCASE_ROOM=str(room),
               LATE_GAME="1" if interview else "0", SHOWCASE_REPLY=str(out / prefix))
    with (out / (role+".log")).open("w") as f:
        processes[role] = subprocess.Popen([os.environ["GODOT_BIN"], "--path", root,
            "--resolution", "1280x720", "--disable-vsync", "--rendering-method", "gl_compatibility",
            "--rendering-driver", "opengl3", "--fixed-fps", "30", "--write-movie",
            out / (role+".avi"), "res://debug/Tour.tscn"],env=env,stdout=f,stderr=subprocess.STDOUT)

def transcode(role):
    movie = out / (role+".avi")
    if not movie.is_file():
        return
    subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",movie,"-c:v","libx264",
                    "-pix_fmt","yuv420p","-crf","16","-preset","veryfast","-threads","4",
                    "-c:a","aac","-b:a","192k","-ar","48000","-movflags","+faststart",out/(("late" if interview else role)+".mp4")],check=True)

def inspect(role):
    log = (out / (role + ".log")).read_text(errors="replace")
    events = [json.loads(s[5:]) for s in log.splitlines() if s.startswith("FILM ")]
    play = [x["scores"] for x in events if x["tag"]=="result"]
    print(role, len(events), play, flush=True)
    if processes[role].returncode or "SCRIPT ERROR" in log or ("RECORDED "+role) not in log:
        print("::error title=Capture::"+role+" "+str([x for x in log.splitlines() if 'ERROR' in x or 'FILM' in x][-6:])[:800])
        raise RuntimeError("Check the " + role + " log")
    return play

try:
    for marker in (room, out/"roomhost",out/"roomguest"):
        marker.unlink(missing_ok=True)
    capture(roles[0])
    if roles[0]=="host":
        limit=time.monotonic()+75
        while not room.exists() and time.monotonic()<limit and processes["host"].poll() is None:
            time.sleep(.08)
        if not room.exists(): raise RuntimeError("room did not open")
    else:
        processes["coach"].wait(timeout=350)
    if len(roles)>1: capture(roles[1])
    for proc in processes.values():
        proc.wait(timeout=1450)
finally:
    for proc in processes.values():
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=8)
    for role in processes:
        transcode(role)
scores = [inspect(r) for r in roles]
if roles[0]=="host":
    if scores[0]!=scores[1] or len(scores[0])!=8:
        raise RuntimeError("Different outcomes on the two clients")
    print("::notice title=Eight rounds::"+str(scores[0]))
else:
    for n in [1,2]:
        msg=(out/f"{prefix}{n}.txt").read_text().strip()
        if not msg or "<tool" in msg or "<think" in msg: raise RuntimeError("Check AI output")
        print("::notice title=Live reply::"+msg[:350])
