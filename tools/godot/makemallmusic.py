#!/usr/bin/env python3
"""tools/godot/makemallmusic.py: the music of Riverdale Mall, made from nothing (no samples, no licence): a soft kalimba over warm
chords, 84 beats a minute, 16 bars that loop without a seam. Writes godot/audio/beds/mall_music.ogg (needs numpy and ffmpeg)."""
import numpy as np, subprocess, os
SR=32000; BPM=84; beat=60/BPM; bars=16; N=int(round(bars*4*beat*SR)); out=np.zeros((N,2)); rng=np.random.default_rng(26)
def add(sig,t,pan=0.,g=1.):
    i=int(t*SR)%N; idx=(i+np.arange(len(sig)))%N
    np.add.at(out[:,0],idx,sig*g*np.sqrt(.5-.5*pan)); np.add.at(out[:,1],idx,sig*g*np.sqrt(.5+.5*pan))
hz=lambda m:440*2**((m-69)/12)
def kal(m,d=1.6):
    t=np.arange(int(d*SR))/SR; f=hz(m)
    return (np.sin(2*np.pi*f*t)*np.exp(-t*3.2)+.22*np.sin(2*np.pi*f*5.4*t)*np.exp(-t*14)+.12*np.sin(2*np.pi*f*2*t)*np.exp(-t*6))*np.minimum(1,t*400)
def pad(m,d):
    n=int(d*SR); t=np.arange(n)/SR; f=hz(m); e=np.minimum(1,t/.5)*np.minimum(1,(d-t)/.7)
    return sum(np.sin(2*np.pi*f*k*(1+dt)*t+p)/k**1.8 for k in (1,2,3) for dt,p in ((-.0015,0),(.0015,1)))*e
def bass(m,d=.9):
    t=np.arange(int(d*SR))/SR; return np.tanh(1.5*np.sin(2*np.pi*hz(m)*t))*np.exp(-t*2.6)*np.minimum(1,t*150)
def shaker(d=.07):
    n=int(d*SR); x=rng.normal(size=n); x=np.diff(x,prepend=0); return x*np.exp(-np.arange(n)/SR*55)
CH=[(48,[60,64,67,71]),(45,[57,60,64,67]),(53,[57,60,65,69]),(43,[59,62,65,69])]
penta=[72,74,76,79,81,84]
mel=[2,None,3,None,4,3,2,None, 1,None,2,0,None,None,1,None, 3,None,4,5,None,4,3,None, 2,None,1,None,2,None,None,None]
for b in range(bars):
    r,c=CH[b%4]; t0=b*4*beat
    for m in c: add(pad(m,4*beat+.6),t0,(m%5-2)*.2,.035)
    for q,m in ((0,r),(1.5,r+7),(2,r),(3.5,r+12)): add(bass(m-0),t0+q*beat,0,.13)
    for e in range(8): add(shaker(),t0+(e+(.12 if e%2 else 0))*beat/2,.35,.018 if e%2 else .03)
    for e in range(8):                                    # quiet broken chord
        add(kal(c[(e*3)%4]+12,1.1),t0+(e+(.12 if e%2 else 0))*beat/2,-.45,.045)
    if b%8 not in (6,7):
        for e in range(8):
            k=mel[(b%4)*8+e]
            if k is not None: add(kal(penta[k]),t0+(e+(.12 if e%2 else 0))*beat/2,.15,.12+.02*rng.random())
out/=np.abs(out).max()/.8
here=os.path.dirname(os.path.abspath(__file__)); dst=os.path.join(here,'../../godot/audio/beds/mall_music.ogg')
p=subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-c:a','libvorbis','-q:a','2',dst],input=out.astype('<f4').tobytes()); print(N/SR,'s',os.path.getsize(dst)//1024,'KB')
