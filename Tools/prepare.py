"""Extract a transparent, time-indexed sprite and the complete laugh from the supplied screen recording."""
import json
from pathlib import Path
import subprocess
import sys
import wave

import cv2 as cv
import numpy as np

source, target, ffmpeg = sys.argv[1:4]
out = Path(target)
out.mkdir(parents=True, exist_ok=True)
frames = out / "Poses"
frames.mkdir(exist_ok=True)

def media(*options):
    return subprocess.check_output([ffmpeg, "-v", "error", "-i", source, *options, "-"])

# The recording goes quiet at 12.71, then starts another, unrelated burst at 12.94.
# 0.34 s for the incoming file. Keep the inhale and give the last syllable a short room tail.
def extract_laugh():
    rate = 44100
    samples = np.frombuffer(media("-map", "0:a:0", "-af", "highpass=f=78,lowpass=f=11000", "-ac", "1",
                                  "-ar", str(rate), "-t", "13", "-f", "f32le"), dtype="<f4")
    clip = samples[round(10.285 * rate):round(12.865 * rate)].astype(np.float64)
    t = np.arange(len(clip)) / rate + 10.285
    def ramp(a, b):
        return 0.5 - 0.5 * np.cos(np.pi * np.clip((t-a)/(b-a), 0, 1))
    # Ease the volume over the last two beats. Do not move the original timing.
    clip *= ramp(10.285, 10.324) * (1 - 0.45*ramp(12.25, 12.63)) * (1 - ramp(12.595, 12.73))
    mix = np.zeros(3 * rate)
    for ms, gain in [(0,1), (29,0.089), (48,0.064), (68,0.049), (95,0.037), (113,0.021), (149,0.013), (176,0.009)]:
        start = round((0.335 + ms/1000)*rate)
        count = min(len(clip), len(mix) - start)
        mix[start:start+count] += clip[:count] * gain
    # Original is very compressed and close to full scale. Match a soft UI sound.
    mix *= 0.26 / np.max(np.abs(mix))
    with wave.open(str(out / 'Laugh.wav'), 'wb') as f:
        f.setparams((1, 2, rate, 0, 'NONE', ''))
        f.writeframes(np.rint(mix * 32767).astype('<i2').tobytes())

def pose(image):
    # Mask the studio white and the warm cast shadow on the floor. Keep enclosed highlights and teeth.
    intensity = np.min(image, axis=2).astype(np.float32)
    floor = np.clip((np.arange(len(image), dtype=np.float32)[:, None]-700)/100, 0, 1)
    contrast = 247 - intensity - 33*floor
    core = (contrast > (48 + 27*floor)).astype(np.uint8)
    contours, _ = cv.findContours(core, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE)
    solid = cv.drawContours(np.zeros_like(core), [max(contours, key=cv.contourArea)], -1, 1, cv.FILLED)
    x, y, w, h = cv.boundingRect(solid)
    assert x > 3 and y > 3 and x+w < image.shape[1]-3 and y+h < image.shape[0]-3
    kernel = cv.getStructuringElement(cv.MORPH_ELLIPSE, (7, 7))
    inner = cv.erode(solid, kernel)
    outer = cv.dilate(solid, kernel)
    fg = cv.dilate(contrast, kernel)
    estimated = (contrast-10)/np.maximum(78, fg-13)
    edge = np.where(inner, 1., np.where(outer, np.clip((estimated-.14)*1.38,0,1), 0.))
    alpha = cv.GaussianBlur(edge.astype(np.float32), (3,3), .65)
    # Use the nearest interior color on antialiased contour pixels to avoid a white fringe on dark desktops.
    _, indices = cv.distanceTransformWithLabels(1-inner, cv.DIST_L2, 5, labelType=cv.DIST_LABEL_PIXEL)
    rgb = image.copy()
    band = (inner == 0) & (alpha > 0)
    rgb[band] = image[inner == 1][indices[band]-1]
    rgba = np.dstack((rgb.astype(np.float32)*alpha[:,:,None], alpha * 255))
    small = cv.resize(rgba, (330,540), interpolation=cv.INTER_AREA)
    small[:,:,:3] *= 255 / np.maximum(small[:,:,3:], .1)
    return np.clip(np.rint(small),0,255).astype('uint8')

def extract_animation():
    # 30 Hz sample grid. The source's frame times vary. Use PTS, not frame numbers.
    opts = [ffmpeg, "-v","error","-ss","10","-i",source,"-t","3.8","-an","-vf",
            "fps=30,crop=528:864:128:342","-pix_fmt","bgr24","-f","rawvideo","-"]
    pipe = subprocess.Popen(opts,stdout=subprocess.PIPE)
    index = []
    previous = None
    for i in range(114):
        data = pipe.stdout.read(528 * 864 * 3)
        frame = np.frombuffer(data, np.uint8).reshape(864,528,3)
        # The open mouth is the largest dark connected component in the upper half during intake.
        marks = cv.connectedComponentsWithStats(np.uint8(np.max(frame[:424],axis=2)<79))
        m = np.argmax(marks[2][1:,cv.CC_STAT_AREA]) + 1
        mx,my = marks[3][m]
        if 3 <= i <= 17:
            assert marks[2][m,cv.CC_STAT_AREA] > 2600
        # Hold duplicate frames without wasting RAM on compression noise.
        if previous is None or cv.mean(cv.absdiff(frame,previous))[1] > .45:
            previous = frame
            number = i
            tile = pose(frame)
            assert cv.imwrite(str(frames / f"{i:03}.png"), tile, [cv.IMWRITE_PNG_COMPRESSION, 4])
        index.append({"frame":number,"x":round(mx/528,6),"y":round(1-my/864,6)})
    assert pipe.wait()==0
    (out/'Timing.json').write_text(json.dumps(index,separators=(',',':')))
    print('Captured',len(set(p['frame'] for p in index)),'unique poses,',len(index),'time samples')
    print('Intake',index[3:16])
extract_laugh()
extract_animation()
