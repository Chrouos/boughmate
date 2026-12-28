#!/usr/bin/env python3
"""music.py <events.json> <out.wav>: the soundtrack, made from scratch and timed to the cut.
Kalimba by day, a chip-tune lead by night, 100 beats a minute, plus a sound for what happens on screen."""
import json, sys, wave
import numpy as np
R=48000; ev=json.load(open(sys.argv[1])); L=ev['len']; N=int(L*R); B=.6; BAR=4*B
rng=np.random.default_rng(4); dry=np.zeros((N+R*4,2)); wet=np.zeros((N+R*4,2)); sfx=np.zeros((N+R*4,2))
f=lambda m:440*2**((m-69)/12); T=lambda d:np.arange(int(d*R))/R
def put(bus,t,x,g=1,pan=0):
    i=int(t*R)
    if i<0 or i>=N: return
    n=min(len(x),len(bus)-i); bus[i:i+n,0]+=x[:n]*g*np.sqrt((1-pan)/2); bus[i:i+n,1]+=x[:n]*g*np.sqrt((1+pan)/2)
def kalimba(m,d=1.6):
    t=T(d); w=2*np.pi*f(m)*t
    return (np.sin(w)*np.exp(-3.2*t)+.35*np.sin(2.0*w)*np.exp(-6*t)+.16*np.sin(5.4*w)*np.exp(-22*t))*np.minimum(1,t/.003)
def chip(m,d,duty=.25):
    t=T(d); ph=(f(m)*t*(1+.0025*np.sin(2*np.pi*5.5*t)*(t>.15)))%1
    x=np.where(ph<duty,1.,-1.)-(2*duty-1); x=np.convolve(x,np.ones(9)/9,'same')
    return x*np.minimum(1,t/.004)*np.minimum(1,(d-t)/.03)*np.exp(-1.6*t)
def bass(m,d):
    t=T(d); w=2*np.pi*f(m)*t; return (np.sin(w)+.28*np.sin(2*w)+.1*np.sin(3*w))*np.minimum(1,t/.008)*np.exp(-2.2*t)*np.minimum(1,(d-t)/.04)
def pad(ms,d):
    t=T(d); x=sum(np.sin(2*np.pi*f(m)*t*k+p)/(j+1) for m in ms for j,(k,p) in enumerate([(1,0),(1.004,1),(2,.5)]))
    return x/len(ms)*np.minimum(1,t/.5)*np.minimum(1,(d-t)/.6)
def kick():
    t=T(.28); return np.sin(2*np.pi*(48*t+5.5*(1-np.exp(-t*28))))*np.exp(-13*t)
def noise(d,k,hi=True):
    t=T(d); x=rng.standard_normal(len(t)); x=np.diff(x,prepend=0) if hi else np.convolve(x,np.ones(24)/24,'same'); return x*np.exp(-k*t)
def clap(): return noise(.16,30)*.5+noise(.16,24,False)*1.2
# F  C  Dm  Bb: warm, and it never quite settles until the end.
CH=[[65,69,72,76],[64,67,72,76],[62,65,69,72],[62,65,70,74]]; RT=[41,36,38,34]
DAY=[[(0,81),(1.5,79),(2,77),(3,72)],[(0,76),(1,79),(2.5,72)],[(0,77),(1.5,76),(2,74),(3,69)],[(0,74),(1,77),(2,82),(3,81)]]
NITE=[[(0,77),(.5,81),(1,84),(2,81),(2.5,79),(3,77)],[(0,79),(1,76),(1.5,72),(2,76),(3,79)],[(0,81),(.5,77),(1,74),(2,77),(2.5,81),(3,86)],[(0,84),(1,82),(1.5,81),(2,77),(3,79)]]
night=(ev['night'][0]+.2,ev['day'][0]) if ev['night'] else (1e9,1e9)
end=ev['end']; bars=int(np.ceil(end/BAR)); intro=2 if L>40 else 0
for b in range(bars):
    t0=b*BAR; c=b%4; dark=night[0]-1<=t0<night[1]-1; last=b==bars-1; quiet=b<intro
    if t0>=end-.3: break
    put(wet,t0,pad([m-12 for m in CH[c]],min(BAR+.5,end-t0+.3)),.10)
    for i in range(8):
        t=t0+i*B/2
        if t>=end-.1: break
        m=CH[c][[0,2,1,3,2,3,1,2][i]]
        if dark: put(wet,t,chip(m,.2,.5),.022,.35*(-1)**i)
        elif not quiet or i%2==0: put(wet,t,kalimba(m),.075,.4*(-1)**i)
        if not quiet: put(dry,t+(.02 if i%2 else 0),noise(.05,90),.028 if i%2 else .014,.2)
    for beat,m in (NITE if dark else DAY)[c]:
        t=t0+beat*B
        if t<end-.1 and not (quiet and b==0):
            if dark: put(wet,t,chip(m,.42),.045)
            else: put(wet,t,kalimba(m,2),.15,.08)
    if quiet: continue
    for beat,d in [(0,1.4),(1.5,.5),(2.5,1.2)]:
        if t0+beat*B<end-.1: put(dry,t0+beat*B,bass(RT[c]+(12 if RT[c]<36 else 0),d*B),.2)
    for beat in (0,2,2.5) if c%2 else (0,2):
        if t0+beat*B<end-.1: put(dry,t0+beat*B,kick(),.34)
    for beat in (1,3):
        if t0+beat*B<end-.1: put(dry,t0+beat*B,clap(),.05)
# The end settles on F.
for i,m in enumerate([53,60,65,69,72,77,81,84]): put(wet,end+.02+i*.07,kalimba(m,4),.15,.5*(i/7-.5))
put(dry,end,bass(41,2.4),.24); put(wet,end,pad([53,57,60,65],min(5,L-end)),.13); put(dry,end,kick(),.3)
def sweep(a,b,d,g=1):
    t=T(d); return np.sin(2*np.pi*np.cumsum(np.linspace(a,b,len(t)))/R)*np.sin(np.pi*t/d)*g
def chirp(t):
    for k,(a,b,d) in enumerate([(3100,4300,.07),(3900,2900,.06),(3300,4700,.09)]): put(sfx,t+k*.12,sweep(a,b,d),.055,.3)
def whoosh(t,g=.05):
    x=T(.32); n=np.convolve(rng.standard_normal(len(x)),np.ones(14)/14,'same')*np.sin(np.pi*x/.32)**2; put(sfx,t-.08,n,g*2.2)
for t in ev['bird']: chirp(t+.1); chirp(t+1.1)
for t in ev['cards']:
    for k,m in enumerate((81,86)): put(sfx,t+.05+k*.11,kalimba(m,1.2),.2)
for t in ev['clicks']:
    put(sfx,t,noise(.02,260),.32); put(sfx,t+.075,noise(.015,320),.16)
    for k,m in enumerate((77,84,89)): put(sfx,t+.14+k*.07,kalimba(m,1),.13)
for t in ev['panels']: whoosh(t); put(sfx,t+.05,sweep(240,420,.09),.08)
for t in ev['pets']:
    for k,m in enumerate([65,67,69,72,74,77,79,81,84]): put(sfx,t+k*.07,kalimba(m,.8),.13,(k-4)/6)
# A small room for the melodic parts.
ir=T(1.3); ir=rng.standard_normal((len(ir),2))*np.exp(-5.2*ir)[:,None]; ir=np.stack([np.convolve(ir[:,c],np.ones(6)/6,'same') for c in (0,1)],1); ir/=np.sqrt((ir**2).sum(0))
size=2**int(np.ceil(np.log2(len(wet)+len(ir)))); bus=wet+sfx*.6
room=np.fft.irfft(np.fft.rfft(bus,size,0)*np.fft.rfft(ir,size,0),size,0)[:len(wet)]
x=(dry+wet+sfx+room*.22)[:N]; x*=np.minimum(1,(L-np.arange(N)/R)/1.4)[:,None]; x*=np.minimum(1,np.arange(N)/R/.05)[:,None]
x=np.tanh(x/np.abs(x).max()*1.5)*.8
with wave.open(sys.argv[2],'wb') as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype('<i2').tobytes())
