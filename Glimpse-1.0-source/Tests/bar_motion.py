"""Model the bar slide and reversals. AppKit compositing requires a Mac."""
from pathlib import Path
import re

source = (Path(__file__).parents[1] / 'main.swift').read_text()
curve = re.search(r'let easing = CAMediaTimingFunction\(controlPoints: (.*?)\)', source)
x1, y1, x2, y2 = map(float, curve[1].split(', '))
assert 'self.topSpace.constant = slide ? 26 : target' in source
assert 'motion.fromValue = down * (start-26)' in source
assert 'motion.toValue = down * (target-26)' in source
assert 'self.barGeneration == generation' in source

def bezier(t, p, q):
    return 3*(1-t)**2*t*p + 3*(1-t)*t*t*q + t**3

for axis in (-1, 1):
    for height in (280, 720, 1080, 2160):
        for start in range(26, 69):
            for target in (26, 68):
                previous = start
                for frame in range(101):
                    t = frame / 100
                    progress = bezier(t, y1, y2)
                    shift = axis * ((start-26)*(1-progress) + (target-26)*progress)
                    top = 26 + axis*shift
                    assert top + (height-26) >= height - 1e-8
                    assert (top-previous)*(target-start) >= -1e-8
                    previous = top
                assert previous == target
print('Toolbar geometry passed for both axes, four heights and 43 starting positions')
