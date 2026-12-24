import math
import random
import struct
import sys
import wave
from pathlib import Path

SOUND_DIR = Path(__file__).resolve().parent.parent / "art" / "sounds"


def _sound_path(name):
    SOUND_DIR.mkdir(parents=True, exist_ok=True)
    return str(SOUND_DIR / name)


def _write_wav(filename, samples, sample_rate):
    num_samples = len(samples)
    with wave.open(filename, "w") as wav_file:
        wav_file.setparams((1, 2, sample_rate, num_samples, "NONE", "not compressed"))
        for sample in samples:
            pcm_value = int(max(-1.0, min(1.0, sample)) * 32767)
            wav_file.writeframes(struct.pack("<h", pcm_value))


def _read_wav(filename):
    with wave.open(filename, "r") as wav_file:
        channels = wav_file.getnchannels()
        sample_width = wav_file.getsampwidth()
        sample_rate = wav_file.getframerate()
        frames = wav_file.readframes(wav_file.getnframes())
    if sample_width != 2:
        raise ValueError(f"{filename} must be 16-bit PCM")
    count = len(frames) // 2
    packed = struct.unpack("<" + "h" * count, frames)
    if channels == 1:
        samples = [value / 32767.0 for value in packed]
    else:
        samples = []
        for i in range(0, count, channels):
            samples.append(sum(packed[i : i + channels]) / (channels * 32767.0))
    return samples, sample_rate


def generate_splat(filename=None, duration=0.5, sample_rate=44100):
    if filename is None:
        filename = _sound_path("splat.wav")
    num_samples = int(sample_rate * duration)

    # Random seed for reproducible organic texture (remove for a new variation each run)
    random.seed(42)

    # Filter memories
    slap_lp = 0.0
    slap_hp_x = 0.0
    slap_hp_y = 0.0
    smack_lp = 0.0
    smack_bp = 0.0
    wet_lp = 0.0
    wet_bp = 0.0
    pulp_lp = 0.0
    pulp_bp = 0.0
    mod_lp = 0.0
    drop_lp = 0.0

    # Pulp pockets that collapse as the fruit flattens
    bubbles = []
    t_bubble = 0.004
    while t_bubble < 0.16:
        bubbles.append(
            {
                "start": t_bubble,
                "freq": random.uniform(480.0, 1600.0),
                "amp": random.uniform(0.08, 0.26) * math.exp(-t_bubble * 8.0),
                "decay": random.uniform(50.0, 100.0),
                "rise": random.uniform(8.0, 20.0),
            }
        )
        t_bubble += random.uniform(0.008, 0.024)

    # Juice droplets flicking off the pavement after the main slap
    droplets = []
    t_drop = 0.04
    while t_drop < 0.32:
        droplets.append(
            {
                "start": t_drop,
                "freq": random.uniform(1000.0, 2800.0),
                "amp": random.uniform(0.05, 0.16) * math.exp(-(t_drop - 0.04) * 5.5),
                "decay": random.uniform(75.0, 150.0),
            }
        )
        t_drop += random.uniform(0.012, 0.038)

    # Smaller follow-up splats as chunks of pulp hit the pavement
    mini_splats = []
    t_mini = random.uniform(0.07, 0.095)
    while t_mini < 0.40:
        mini_splats.append(
            {
                "start": t_mini,
                "amp": random.uniform(0.22, 0.48) * math.exp(-(t_mini - 0.07) * 3.2),
                "slap_decay": random.uniform(95.0, 150.0),
                "wet_decay": random.uniform(20.0, 34.0),
                "smack_freq": random.uniform(260.0, 480.0),
                "wet_cutoff": random.uniform(900.0, 1700.0),
                "slap_lp": 0.0,
                "slap_hp_x": 0.0,
                "slap_hp_y": 0.0,
                "wet_lp": 0.0,
                "wet_bp": 0.0,
            }
        )
        t_mini += random.uniform(0.028, 0.065)

    # Soften and quiet the follow-up droplets without changing the main splat
    for d in droplets:
        d["freq"] *= 0.62
        d["amp"] *= 0.38
        d["decay"] *= 0.62
    for m in mini_splats:
        m["amp"] *= 0.48
        m["slap_decay"] *= 0.78
        m["wet_decay"] *= 0.82
        m["smack_freq"] *= 0.82
        m["wet_cutoff"] *= 0.68

    with wave.open(filename, "w") as wav_file:
        # 1 channel (mono), 2 bytes (16-bit), sample_rate
        wav_file.setparams((1, 2, sample_rate, num_samples, "NONE", "not compressed"))

        for i in range(num_samples):
            t = i / sample_rate
            progress = i / num_samples
            noise = random.uniform(-1.0, 1.0)

            # 1. Soft pulp thud: short and muted, so the fruit reads as rotten rather than solid
            thud_freq = 88.0 * math.exp(-t * 24.0) + 46.0
            thud = math.sin(2.0 * math.pi * thud_freq * t) * math.exp(-t * 34.0)

            # 2. Pavement slap: bright wet contact, plus a short mid smack
            slap_lp += 0.38 * (noise - slap_lp)
            slap_hp = 0.82 * (slap_hp_y + slap_lp - slap_hp_x)
            slap_hp_x = slap_lp
            slap_hp_y = slap_hp
            slap = slap_hp * math.exp(-t * 88.0)

            smack_noise = noise * math.exp(-t * 48.0)
            smack_f = 2.0 * math.sin(math.pi * 380.0 / sample_rate)
            smack_hp = smack_noise - smack_lp - 0.55 * smack_bp
            smack_bp += smack_f * smack_hp
            smack_lp += smack_f * smack_bp
            smack_tone = math.sin(2.0 * math.pi * 240.0 * t) * math.exp(-t * 42.0)
            smack = smack_bp * 1.1 + smack_tone * 0.45

            # 3. Wet squelch: resonant midrange noise with irregular pulp flutter
            mod_lp += 0.018 * (random.uniform(-1.0, 1.0) - mod_lp)
            flutter = 0.18 + 0.82 * (0.5 + 0.5 * math.tanh(mod_lp * 7.5))
            wet_attack = 1.0 - math.exp(-t * 160.0)
            wet_noise = noise * flutter * wet_attack * math.exp(-t * 8.8)
            wet_cutoff = 1550.0 * math.exp(-t * 7.5) + 480.0 + 280.0 * mod_lp
            wet_f = 2.0 * math.sin(math.pi * min(max(wet_cutoff, 200.0), sample_rate * 0.45) / sample_rate)
            wet_q = 0.38
            wet_hp = wet_noise - wet_lp - wet_q * wet_bp
            wet_bp += wet_f * wet_hp
            wet_lp += wet_f * wet_bp

            # 4. Pulp body: thicker low-mid squish as the fruit spreads on the pavement
            pulp_env = (1.0 - math.exp(-t * 55.0)) * math.exp(-t * 12.5)
            pulp_noise = noise * flutter * pulp_env
            pulp_cutoff = 720.0 * math.exp(-t * 5.0) + 280.0
            pulp_f = 2.0 * math.sin(math.pi * pulp_cutoff / sample_rate)
            pulp_hp = pulp_noise - pulp_lp - 0.62 * pulp_bp
            pulp_bp += pulp_f * pulp_hp
            pulp_lp += pulp_f * pulp_bp

            # 5. Collapsing pulp bubbles
            bubble = 0.0
            for b in bubbles:
                bt = t - b["start"]
                if 0.0 <= bt < 0.04:
                    freq = b["freq"] * (1.0 + b["rise"] * bt)
                    bubble += (
                        math.sin(2.0 * math.pi * freq * bt)
                        * b["amp"]
                        * math.exp(-bt * b["decay"])
                    )

            # 6. Secondary wet droplets
            droplet = 0.0
            for d in droplets:
                dt = t - d["start"]
                if 0.0 <= dt < 0.028:
                    droplet += (
                        math.sin(2.0 * math.pi * d["freq"] * dt)
                        * d["amp"]
                        * math.exp(-dt * d["decay"])
                    )
            drop_lp += 0.28 * (droplet - drop_lp)

            # 7. Smattering of smaller splats after the main impact
            mini = 0.0
            for m in mini_splats:
                mt = t - m["start"]
                if 0.0 <= mt < 0.09:
                    mini_noise = random.uniform(-1.0, 1.0)
                    m["slap_lp"] += 0.26 * (mini_noise - m["slap_lp"])
                    mini_hp = 0.88 * (m["slap_hp_y"] + m["slap_lp"] - m["slap_hp_x"])
                    m["slap_hp_x"] = m["slap_lp"]
                    m["slap_hp_y"] = mini_hp
                    mini_slap = mini_hp * math.exp(-mt * m["slap_decay"])
                    mini_smack = math.sin(2.0 * math.pi * m["smack_freq"] * mt) * math.exp(-mt * 38.0)
                    mini_wet_noise = mini_noise * math.exp(-mt * m["wet_decay"])
                    mini_f = 2.0 * math.sin(math.pi * m["wet_cutoff"] / sample_rate)
                    mini_hp_f = mini_wet_noise - m["wet_lp"] - 0.55 * m["wet_bp"]
                    m["wet_bp"] += mini_f * mini_hp_f
                    m["wet_lp"] += mini_f * m["wet_bp"]
                    mini += m["amp"] * (mini_slap * 0.70 + mini_smack * 0.28 + m["wet_bp"] * 0.80)

            sample = (
                thud * 0.22
                + slap * 1.45
                + smack * 0.95
                + wet_bp * 1.10
                + pulp_bp * 0.80
                + bubble * 0.55
                + drop_lp * 0.38
                + mini * 0.55
            )

            # Gentle saturation keeps the slap punchy without turning it into a boom
            sample = math.tanh(sample * 1.25)

            # Fade out the very end to prevent clicking
            if progress > 0.9:
                sample *= (1.0 - progress) / 0.1

            pcm_value = int(max(-1.0, min(1.0, sample)) * 32767)
            wav_file.writeframes(struct.pack("<h", pcm_value))

    print(f"Generated '{filename}' ({duration}s)")


def _clip_sample(source_name, start_s, end_s, fade_in_s=0.004, fade_out_s=0.040, peak=0.90):
    source = Path(__file__).resolve().parent / source_name
    samples, sample_rate = _read_wav(str(source))
    start = int(start_s * sample_rate)
    end = int(end_s * sample_rate)
    clip = samples[start:end]

    fade_in = min(len(clip), int(fade_in_s * sample_rate))
    fade_out = min(len(clip), int(fade_out_s * sample_rate))
    for i in range(fade_in):
        clip[i] *= i / fade_in
    for i in range(fade_out):
        clip[-(i + 1)] *= i / fade_out

    level = max(abs(sample) for sample in clip) or 1.0
    clip = [sample * (peak / level) for sample in clip]
    return clip, sample_rate


def generate_dig(filename=None):
    if filename is None:
        filename = _sound_path("dig.wav")

    # First scoop in the longer shovel recording, from just before the bite
    # through the dirt tail. The next hit starts near 1.0s.
    clip, sample_rate = _clip_sample("shovel-digging-dirt.wav", 0.32, 0.62)
    _write_wav(filename, clip, sample_rate)
    duration = len(clip) / sample_rate
    print(f"Generated '{filename}' ({duration:.2f}s)")


def generate_smash(filename=None, duration=0.40, sample_rate=44100):
    if filename is None:
        filename = _sound_path("smash.wav")
    num_samples = int(sample_rate * duration)

    # Reproducible metal strike. Change the seed for a new hit.
    random.seed(23)

    click_lp = 0.0
    click_hp_x = 0.0
    click_hp_y = 0.0
    body_lp = 0.0
    body_bp = 0.0

    # Inharmonic blade modes. A shovel does not ring like a bell.
    modes = [
        {"freq": 486.0, "amp": 0.42, "decay": 11.0},
        {"freq": 812.0, "amp": 0.38, "decay": 13.0},
        {"freq": 1295.0, "amp": 0.34, "decay": 16.0},
        {"freq": 1870.0, "amp": 0.28, "decay": 20.0},
        {"freq": 2740.0, "amp": 0.22, "decay": 26.0},
        {"freq": 3610.0, "amp": 0.16, "decay": 32.0},
    ]
    for mode in modes:
        mode["freq"] *= random.uniform(0.985, 1.015)
        mode["phase"] = random.uniform(0.0, math.pi * 2.0)

    samples = []
    for i in range(num_samples):
        t = i / sample_rate
        progress = i / num_samples
        noise = random.uniform(-1.0, 1.0)

        # 1. Bright metal tick: the first contact of the blade
        click_lp += 0.55 * (noise - click_lp)
        click_hp = 0.90 * (click_hp_y + click_lp - click_hp_x)
        click_hp_x = click_lp
        click_hp_y = click_hp
        click = click_hp * math.exp(-t * 95.0)

        # 2. Blade ring: inharmonic partials with a fast metallic decay
        ring = 0.0
        bend = 1.0 - 0.035 * (1.0 - math.exp(-t * 18.0))
        for mode in modes:
            ring += (
                math.sin(2.0 * math.pi * mode["freq"] * bend * t + mode["phase"])
                * mode["amp"]
                * math.exp(-t * mode["decay"])
            )

        # 3. Packed-earth knock under the clang, so the hit has weight
        knock_freq = 110.0 * math.exp(-t * 14.0) + 52.0
        knock = math.sin(2.0 * math.pi * knock_freq * t) * math.exp(-t * 22.0)

        body_env = math.exp(-t * 28.0)
        body_noise = noise * body_env
        body_f = 2.0 * math.sin(math.pi * 640.0 / sample_rate)
        body_hp = body_noise - body_lp - 0.50 * body_bp
        body_bp += body_f * body_hp
        body_lp += body_f * body_bp

        sample = click * 1.70 + ring * 1.05 + knock * 0.26 + body_bp * 0.32
        sample = math.tanh(sample * 1.15) * 0.82

        if progress > 0.86:
            sample *= (1.0 - progress) / 0.14

        samples.append(sample)

    _write_wav(filename, samples, sample_rate)
    print(f"Generated '{filename}' ({duration}s)")


def generate_ooph(filename=None):
    if filename is None:
        filename = _sound_path("ooph.wav")

    # Male "oof", a short breath out. The source is already one take.
    clip, sample_rate = _clip_sample("male-oof.wav", 0.0, 0.27, fade_out_s=0.020)
    _write_wav(filename, clip, sample_rate)
    duration = len(clip) / sample_rate
    print(f"Generated '{filename}' ({duration:.2f}s)")


def generate_clank(filename=None):
    if filename is None:
        filename = _sound_path("clank.wav")

    # Dropped shovel: first hit, the louder clank, then the bounce as it settles.
    clip, sample_rate = _clip_sample("shovel-drop.wav", 0.05, 1.12, fade_out_s=0.080)
    _write_wav(filename, clip, sample_rate)
    duration = len(clip) / sample_rate
    print(f"Generated '{filename}' ({duration:.2f}s)")


def generate_tada(filename=None):
    if filename is None:
        filename = _sound_path("tada.wav")

    # Short trumpet "ta daaa". Keep the held note and trim the quiet tail.
    clip, sample_rate = _clip_sample("tada-fanfare.wav", 0.0, 1.32, fade_out_s=0.060)
    _write_wav(filename, clip, sample_rate)
    duration = len(clip) / sample_rate
    print(f"Generated '{filename}' ({duration:.2f}s)")


GENERATORS = {
    "splat": generate_splat,
    "dig": generate_dig,
    "smash": generate_smash,
    "ooph": generate_ooph,
    "clank": generate_clank,
    "tada": generate_tada,
}


if __name__ == "__main__":
    choice = sys.argv[1] if len(sys.argv) > 1 else "all"
    if choice == "all":
        for generate in GENERATORS.values():
            generate()
    elif choice in GENERATORS:
        GENERATORS[choice]()
    else:
        names = ", ".join(["all", *GENERATORS])
        print(f"Usage: python sound_effects.py [{names}]")
        sys.exit(1)
