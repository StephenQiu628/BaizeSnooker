#!/usr/bin/env python3
"""Rebuild BAIZE's original effects with Python, NumPy and SciPy.

No recordings, music, network or external synthesis tools are used. The direct
impulses and decay envelopes are analytic. The surrounding room is synthesized
as a small set of discrete reflections and two diffuse late fields. The final
mastering pass edits these original stereo stems for the game mix.
"""
from pathlib import Path
import argparse
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 48000
FX = Path(__file__).resolve().parents[1] / "Resources" / "SFX"
SEED = 20261227
MS = SR / 1000


def filt(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos"), x)


def norm(x):
    return x / max(np.max(np.abs(x)), 1e-12)


class Sound:
    """Excitation bank. Times in milliseconds, centre frequencies in hertz."""
    def __init__(self, duration, rng):
        self.x = np.zeros(round(MS * duration))
        self.rng = rng

    def unit(self, t0, duration):
        i = round(t0 * MS)
        j = min(i + int(duration * MS), len(self.x))
        return np.arange(j - i) / MS, self.x[i:j]

    def pulse(self, start, frequency, amp):
        # Band-limited pressure doublet with zero DC.
        t, x = self.unit(start, 5000 / frequency)
        u = (t * frequency / 1000 - 1.3) * np.pi
        x += amp * (1 - 2 * u * u) * np.exp(-u * u)

    def modes(self, start, scale, modes, attack=.12):
        for f, level, decay in modes:
            t, x = self.unit(start, decay * 9)
            f *= self.rng.uniform(.983, 1.017) * scale
            # A tiny downward bend and differing damping times keep the
            # vibrations inharmonic and prevent metallic, sustained pitches.
            phase = 2 * np.pi * f * (t + .045 * decay * (1 - np.exp(-t / decay))) / 1000
            phase += self.rng.uniform(-.35, .35)
            envelope = np.exp(-t / decay) * (1 - np.exp(-t / attack))
            x += level * envelope * np.sin(phase)

    def texture(self, start, lo, hi, amp, decay, attack=.08):
        t, x = self.unit(start, decay * 8)
        noise = filt(self.rng.normal(size=len(t)), lo, hi)
        noise /= max(np.std(noise), 1e-12)
        x += noise * amp * np.exp(-t / decay) * (1 - np.exp(-t / attack))

    def room(self, direct, early, tail, decay, delay=8.0, saturation=.95):
        dry = norm(filt(self.x, 80, 15500))
        # Soft transient compression. A very short tail ensures no edge click.
        dry = np.tanh(saturation * dry)
        n = len(dry)
        t = np.arange(n) / MS
        both = []
        for ear in (-1, 1):
            h = np.zeros(n)
            h[0] = direct
            for ms, ratio in early:
                offset = self.rng.uniform(-.17, .17) * min(1, ms / 5)
                h[round((ms + ear * offset) * MS)] = ratio * self.rng.uniform(.88, 1.12)
            reflected = signal.fftconvolve(dry, h)[:n]
            a = np.maximum(0, t - delay)
            window = np.exp(-a / decay) * (1 - np.exp(-a / 4.0))
            # Simulate the progressive high-frequency absorption of a large
            # carpeted room. Direct clicks retain high-end detail, while the
            # much longer diffuse tail is warmer and broadens in stereo.
            noise = self.rng.normal(size=n)
            low = filt(noise, 115, 2850, 2)
            high = filt(noise, 2850, 7900, 2) * np.exp(-a / (decay * .63))
            late = (low + .73*high) * window
            far = signal.fftconvolve(dry, late)[:n]
            # Set diffuse level by energy relative to the direct excitation.
            reflected += far * tail * (np.linalg.norm(dry) / max(1e-12,np.linalg.norm(far)))
            both.append(reflected)
        pair = norm(np.array(both).T)
        pair[-768:] *= np.cos(np.linspace(0, np.pi / 2, 768))[:, None]**2
        return pair


def cue(rng, level):
    # Chalk tip, elastic contact and several rapidly damped ash-shaft modes.
    s = Sound(585, rng)
    k = .925 + level * .11
    s.pulse(.15, 2850*k, .85)
    s.modes(.31, k, [(825,.071,5.6),(1296,.14,5.6),(1467,.15,3.6),
                     (2146,.20,3.2),(2396,.28,3.0),(2633,.30,5.6),
                     (3060,.11,2.6),(3950,.28,2.9),(4406,.26,3.4),
                     (5415,.14,1.8),(6710,.115,1.3)])
    s.texture(.20, 1900, 9000, .14+.08*level, 1.4)
    s.texture(.52, 660, 1750, .072, 4.7,.28)
    s.modes(1.5, k, [(786,.078,4.2),(1380,.11,5.4),(2498,.2,2.8),(4000,.16,2.3)])
    s.pulse(3.9, 2570*k, -.21)
    s.texture(3.8, 1550, 5300, .15, 2.6)
    s.texture(8.1, 600, 2200, .009, 12)
    s.x = filt(s.x,115,5670,3)
    return s.room(1,[(1.6,-.24),(4.5,.18),(6.2,-.16),(9.15,.14),(15.7,-.12),
                     (20.2,.083),(28.3,-.063),(34.2,.053),(43,-.047)],
                  1.01,108,delay=8,saturation=1.06)


def collision(rng, level):
    # The ball click is shorter and more broadband than the cue sound.
    s = Sound(353, rng)
    k = .86 + level * .13
    s.pulse(.13, 3000*k, 1.24)
    s.pulse(.40, 2350*k, -.74)
    s.pulse(.55, 4770*k, .40)
    s.modes(.24,k,[(1584,.094,1.7),(1908,.211,1.5),(2225,.30,1.0),
                    (2670,.31,1.23),(2960,.34,1.28),(3143,.32,1.53),
                    (3712,.33,.94),(4135,.26,.81),(4751,.24,.69),(6562,.12,.76)])
    s.texture(.20, 1460, 4960, .22, 1.15)
    s.texture(.19, 5100, 11600, .05+.13*level, 1.23)
    s.texture(.38, 910, 2030, .035, 2.6)
    s.x = filt(s.x,138,3720 + level*420,4)
    return s.room(1,[(.97,-.18),(2.1,.106),(3.4,-.09),(7.91,.34),
                     (9.5,-.17),(11.2,.11),(16.3,-.085),(20,.067)],
                  1.05,67,delay=6,saturation=.98)


def cushion(rng, level):
    s = Sound(314, rng)
    k = .91 + .14*level
    s.pulse(.3, 2058*k, .53)
    s.pulse(.95, 587*k, .57)
    s.texture(.1, 1050, 4310, .13+.086*level, 1.15)
    s.modes(.46,k,[(154,.17,14),(282,.22,12),(424,.23,9.1),(632,.151,7.1),
                    (825,.124,4.95),(1005,.068,5.8),(1655,.089,2.1)],.54)
    s.texture(.35, 165, 968, .159,10,.81)
    s.texture(3.1, 220, 2020, .054,8,1)
    return s.room(1,[(3.2,.23),(6.65,-.14),(11,.1),(17.3,-.07)],.40,51)


def pocket(rng, level):
    # Ball grazes leather, the pocket iron responds, then the ball taps the
    # liner and settles into the woven net. Secondary hit is velocity-dependent.
    s = Sound(812,rng)
    k = .94 + level * .08
    s.pulse(0.15,3210*k,.82)
    s.texture(.19, 1310, 6650,.13,1.7)
    s.modes(.18,k,[(1735,.23,2),(2294,.235,1.5),(3170,.235,1.72),
                   (3980,.19,1.27),(5420,.125,.84)])
    s.modes(.4,k,[(218,.128,13),(445,.21,13.8),(592,.19,14.5),
                  (852,.32,10.1),(919,.24,9.3),(1186,.16,6),
                  (1427,.108,5.),(1807,.099,3.6)],1.89)
    s.texture(.49, 343, 1120, .155,14,1.9)
    # The retained bass is almost entirely in the wooden frame and the
    # damped leather pocket, excited just after the hard first contact.
    s.modes(2.0,k,[(152,.17,24),(219,.19,18),(311,.15,23),(391,.105,19)],2.1)
    s.texture(1.5,140,520,.166,19,1.82)
    s.texture(10.5,110,440,.081,26,3.6)
    s.texture(2.5,1070,3010,.073,7)
    h = 30 - 18*level + rng.uniform(-1.5,2)
    s.pulse(h, 2550*k, .54)
    s.texture(h, 1220, 4950, .132, 1.8)
    s.modes(h+.23,k,[(429,.133,6.2),(897,.187,5.7),(1567,.13,3.1),
                     (2223,.32,2.3),(3235,.19,1.42),(4074,.135,1.3)])
    s.texture(h+8, 200, 1150, .064,17.4,2.0)
    landing = 103-level*23+rng.uniform(-8,8)
    s.pulse(landing, 1052*k, .23)
    s.texture(landing, 124, 610, .143, 19,1.6)
    s.texture(landing+2,440,3040,.038,21,2)
    for j in range(3):
        at = landing + (j+1)*rng.uniform(30,48)
        s.pulse(at,rng.uniform(680,1740),.09/(1+j))
        s.texture(at, 210, 1560, .039/(1+j),10)
    return s.room(1,[(2.7,.29),(5.4,-.21),(9.21,.24),(12.2,-.15),(17.1,.13),
                     (24.1,-.081),(34.4,.072),(49.2,-.048)],
                  .88,120,delay=7,saturation=1.18)


def handclap(rng, hand, brightness):
    """A short palm cavity pulse with staggered finger and skin contacts."""
    s = Sound(46, rng)
    k = hand * rng.uniform(.93, 1.07)
    f = 910 * k
    s.pulse(.14, 2720*k, rng.uniform(.22,.47))
    s.pulse(.23, f, rng.uniform(.67,1.09))
    s.modes(.68,k,[(479,.081,3.1),(868,.125,2.8),(1249,.09,2.0)], .22)
    s.texture(.1, 540*k, 1730*k, .27, 3.15)
    s.texture(.44, 1280*k, 3110*k, .21, 2.61)
    s.texture(1.32, 420, 1500*k, .058, 4.71, .68)
    for contact in (.07, .62, 1.27, 2.18):
        start = contact + rng.uniform(0, .39)
        s.texture(start, 1710, 7200, .246*brightness/(1+.63*start), 1.10)
        s.pulse(start, rng.uniform(2090,3910), rng.uniform(-.47,.44)*brightness)
    return norm(filt(s.x, 192, 8060, 1))


def audience(major):
    """Two loose banks of listeners plus a few distinguishable front seats.

    Each person has their own reaction time, tempo, hand shape, accent,
    nearest ear and stopping time. There is no loop or continuous noise bed.
    """
    rng = np.random.default_rng(SEED + (131 if major else 97))
    length = 2.50 if major else 1.61
    n = round(length*SR)
    mix = np.zeros((n,2))
    layers = [(6 if major else 4, .89, 2.5),
              (15 if major else 10, .50, 5.1),
              (28 if major else 17, .25, 9.6)]
    for layer, (people, gain, metres) in enumerate(layers):
        bus = np.zeros_like(mix)
        for person in range(people):
            side = (1 if person%2 else -1) * rng.uniform(.22,.94)
            distance = metres * rng.uniform(.83,1.21)
            pan = np.sqrt([1-side*.71,1+side*.71])
            delay = np.rint(SR * (distance/343 + .00032*np.array([side,-side]))).astype(int)
            hand = rng.uniform(.73,1.41)
            brightness = rng.uniform(.78,1.3) * (1 - .18*layer)
            loudness = gain * rng.uniform(.67,1.14)
            interval = rng.uniform(.174,.288)
            start = .080 + rng.triangular(0,.132,.324) + .012*layer
            finish = rng.uniform(1.19,2.11) if major else rng.uniform(.65,1.23)
            # Early and late front-row taps keep a distinct, human edge.
            if layer == 0 and person == 0:
                start, finish = .111, length-.37
            at = start
            beat = 0
            while at < finish:
                pulse = handclap(rng,hand,brightness)
                attack = min(1.0, .38 + (at-.09)*2.3)
                fade = np.clip((length-.27-at)/(.85 if major else .61), .13, 1)
                accent = rng.uniform(.64,1.03) * (.91 if beat % 2 else 1)
                pulse *= loudness * attack * fade * accent
                for channel in (0,1):
                    i = round(at*SR) + delay[channel]
                    bus[i:i+len(pulse),channel] += pan[channel]*pulse
                at += interval * rng.uniform(.89,1.12)
                interval *= rng.uniform(.974,1.045)
                beat += 1
        # Distance absorbs high frequencies and changes the direct-to-room
        # ratio. Discrete wall bounces precede a quiet, dark diffusion tail.
        for channel in (0,1):
            direct = filt(bus[:,channel],140,[7600,5300,3370][layer],2)
            mix[:,channel] += direct
            for ms, weight in [(6.9,.17), (12.6,-.129), (20.8,.105), (37.1,-.084)]:
                offset = round(MS*(ms+rng.uniform(-1.6,1.6)))
                mix[offset:,1-channel] += direct[:-offset]*weight
            t = np.arange(round(.62*SR))/SR
            envelope = np.exp(-t/.098) * np.clip((t-.016)/.028,0,1)
            h = filt(rng.normal(size=len(t)),151,3300,1) * envelope
            h *= [.41,.67,.96][layer] / np.linalg.norm(h)
            mix[:,channel] += signal.fftconvolve(direct,h)[:n]
    mix[-12000:] *= np.cos(np.linspace(0,np.pi/2,12000))[:,None]**2
    return norm(mix)


def stereo_band(x,lo,hi,n=2):
    sos=signal.butter(n,(lo,hi),btype='band',fs=SR,output='sos')
    return signal.sosfilt(sos,x,axis=0)

def take(x,speed=1.,delay=0.,length=None):
    length=len(x) if length is None else length
    i=round(SR*delay)
    y=signal.resample_poly(x,200,round(200*speed),axis=0) if speed != 1 else x
    ret=np.zeros((length,2))
    ret[i:min(length,i+len(y))]=y[:length-i]
    return ret

def master(bank):
    """Rebalance the 1.0 stereo stems. Times are in seconds in this pass."""
    out={}
    for name,x in bank.items():
        group,idx=name.split('-')
        u=int(idx)/dict(strike=3,ball=4,rail=2,pocket=3,applause=1,ovation=1)[group]
        t=(np.arange(len(x))/SR)[:,None]
        exp=lambda delay,tau: np.exp(-np.maximum(0,t-delay)/tau)
        if group=='strike':
            # Keep some leather contact at the head. Reduce the long, bright
            # shaft buzz and bring up the natural low-mid wood resonance.
            dark=take(x,.605+.151*u)
            low=stereo_band(dark,250,1250,2)
            edge=stereo_band(x,1350,4950+u*1350,2)
            rolled=take(bank['rail-'+str(round(2*u))],1.03,0.00046,len(x))
            y=(low*.76+dark*.39+edge*(.32+.24*u))*(.44+.56*exp(.003,.018))
            y+=stereo_band(rolled,140,835)*.37*exp(.0023,.01)
            snap=bank['ball-'+str(round(u*4))]
            y+=take(stereo_band(snap,900,4200),1,.00095,len(x))*.24*exp(.0015,.003)
            y=stereo_band(y,120,6750,1)
        elif group=='ball':
            # A short, distinct contact above the cue tip, less room slap.
            y=take(x,.86+.125*u)*(.54+.46*exp(.004,.023))
            y=stereo_band(y,410,6150,2)*.86 + stereo_band(y,500,1960,1)*.35
        elif group=='rail':
            y=stereo_band(x,130,2200)*(.65+.35*exp(.005,.026))
        elif group=='pocket':
            # Three distinct phases of the old pocket effect. Light facing,
            # padded liner, then a much softer net catch.
            edge=stereo_band(x,750,4880,2)*exp(.0015,.006)
            liner=stereo_band(x,220,1760,2)*exp(.005,.012)
            net=stereo_band(x,135,1230,2)*exp(.011,.041)
            y=edge*(.34+.20*u) + stereo_band(x,240,920,2)*exp(.001,.008)*.19
            y+=take(liner,.85+.25*u,.050-.024*u)*.395
            y+=take(net,.76+.13*u,.135-.016*u)*.211
            y+=stereo_band(x,210,2450,1)*(.103+.04*u)
            y+=take(stereo_band(x,1400,4550,1)*exp(.004,.008),.82,.091-.034*u)*.119
            # A quiet, fluttering trace from the previous liner and net.
            flutter=stereo_band(x,415,2460)
            y+=take(flutter,.70+.14*u,.094-.015*u)*.072
            y+=take(flutter[:,::-1],.66+.12*u,.121-.016*u)*.048
        else:
            # Widen the distant seats with differently timed returns of the
            # existing applause and taper the outer rows into the room.
            long = group=='ovation'
            width = 3.22 if long else 2.08
            n=round(SR*width)
            orig=take(x,.965,.115,n)
            far=take(bank['ovation-0' if long else 'applause-0'][:,::-1],.892,.155,n)
            back=take(bank['applause-0'],1.12,.263,n)
            y=orig*.88 + far*.64 + back*.41
            if long:
                y+=take(bank['applause-0'][:,::-1],.87,.975,n)*.46
            y=stereo_band(y,155,5500) + .47*stereo_band(y,135,680) +.45*stereo_band(y,1850,5200)
            t=(np.arange(n)/SR)[:,None]
            y*=np.clip((width-t-.035)/.55,0,1)
        y-=np.mean(y,axis=0)*0.9
        y*=np.clip(t/.00025,0,1)*np.clip((len(y)/SR-t-1/SR)/.020,0,1)
        # Peak cap and matched energy within each velocity layer.
        y=y/max(np.max(np.abs(y)),1e-9)
        energy=np.mean(np.sum(y*y,axis=0))/48
        target=dict(strike=1.10,ball=.58,rail=1.08,pocket=2.32,applause=23,ovation=37)[group]
        out[name]=y*min(1,np.sqrt(target/energy))
    return out


def create(crowd_only=False):
    rng = np.random.default_rng(SEED)
    banks = {'applause-0':audience(False), 'ovation-0':audience(True)}
    if crowd_only:
        return master(banks)
    for prefix, function, n in [('strike',cue,4),('ball',collision,5),('rail',cushion,3),('pocket',pocket,4)]:
        for i in range(n):
            banks[f'{prefix}-{i}'] = function(rng, i/(n-1))
    return master(banks)


def write(path, data):
    assert np.isfinite(data).all() and np.max(np.abs(data))<=1.0
    wavfile.write(path,SR,np.rint(30000*data).astype(np.int16))


def demo(banks):
    seq = [(.16,'strike-2',.52,0),(.36,'ball-2',.48,.21),(.68,'pocket-2',.43,.4),
           (1.54,'strike-1',.54,0),(1.86,'ball-1',.45,-.17),(2.14,'rail-1',.43,-.39),
           (2.58,'rail-0',.25,.35),
           (3.42,'strike-3',.67,0),(3.64,'ball-4',.71,-.12),
           (3.77,'ball-2',.58,.12),(4.02,'pocket-3',.49,-.4),
           (5.25,'strike-0',.45,0),(5.62,'ball-0',.45,-.2),(5.96,'pocket-0',.37,.4)]
    output = np.zeros((7*SR,2))
    for time,name,volume,pan in seq:
        sample = banks[name]
        i = round(time*SR)
        output[i:i+len(sample)] += sample*volume*np.array([1-max(0,pan),1+min(0,pan)])
    return output


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--demo',type=Path,help='write an optional audition mix')
    parser.add_argument('--check',action='store_true',help='compare regenerated samples without overwriting')
    parser.add_argument('--crowd-only',action='store_true',help='only build the two audience samples')
    args = parser.parse_args()
    if args.demo and args.crowd_only:
        parser.error('--demo requires the impact samples')
    assets = create(args.crowd_only)
    if not args.check:
        FX.mkdir(exist_ok=True,parents=True)
    for name,sound in assets.items():
        file = FX / (name+'.wav')
        if not args.check:
            write(file,sound)
        rate,samples = wavfile.read(file)
        assert rate == SR and samples.dtype == np.int16
        assert np.array_equal(samples,np.rint(sound*30000).astype(np.int16)),name
        assert samples.shape[1] == 2 and np.max(abs(samples[-1]))<2
    print(f'Validated {len(assets)} stereo effects at {SR} Hz.')
    if args.demo:
        write(args.demo,demo(assets))
