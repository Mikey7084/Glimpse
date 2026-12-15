"""Render with --write or verify the bundled PCM cues. No external samples."""
import math, random, struct, sys, wave
from pathlib import Path

rate = 48000
folder = Path(__file__).resolve().parents[1] / "Sounds"
# Length in milliseconds, initial and final filter centers, peak amplitude.
clicks = {"touch": (36,2600,1700,.052), "dock": (49,2110,1350,.054),
          "lift": (55,1800,2800,.049), "settle": (52,2050,1250,.045)}
sweeps = {"expand": (151,920,1900,.029), "fold": (145,1700,820,.028),
          "receive": (276,650,2100,.043)}

def render(name, spec):
    ms, lo, hi, peak = spec
    count = ms*48
    rng = random.Random(name)
    out = []
    # Two cascaded, moving bandpass filters shape a breath of air. The
    # short cues use a pair of close contact noises with no pitched strike.
    state = [[0.,0.,0.,0.] for _ in range(2)]
    for i in range(count):
        u = i/(count-1)
        t = i/rate
        freq = lo*(hi/lo)**(u*u*(3-2*u))
        omega = math.tau*freq/rate
        c = math.cos(omega)
        a = math.sin(omega)/(2*(1.12 if name in sweeps else .84))
        v = rng.gauss(0,1)
        for s in state:
            y = (a*(v-s[1])+2*c*s[2]-(1-a)*s[3])/(1+a)
            s[:] = v,s[0],y,s[2]
            v = y
        if name in sweeps:
            env = math.sin(math.pi*u)**2.4 * (1.4-u)
        else:
            def contact(x):
                return x*math.exp(1-x) if x>0 else 0
            env = (contact(u*22)+.37*contact((u-.22)*13))*(1-u)**2
        out.append(v*env)
    scale = 32767*peak/max(map(abs,out))
    return struct.pack('<%dh'%count, *(round(v*scale) for v in out))

for name, spec in {**clicks,**sweeps}.items():
    path = folder/(name+'.wav')
    if '--write' in sys.argv:
        with wave.open(str(path),'wb') as wav:
            wav.setparams((1,2,rate,0,'NONE',''))
            wav.writeframes(render(name,spec))
    with wave.open(str(path),'rb') as wav:
        assert wav.getparams()[:3] == (1,2,rate)
        count = wav.getnframes()
        data = struct.unpack('<%dh'%count, wav.readframes(count))
        assert count == spec[0]*48 and data[0] == data[-1] == 0
        assert abs(max(map(abs,data))/32767-spec[3]) < .0001
        rms = math.sqrt(sum(v*v for v in data)/count)/32768
        assert .001 < rms < .011
        print(name, spec[0], 'ms', round(20*math.log10(rms),1), 'dBFS RMS')
