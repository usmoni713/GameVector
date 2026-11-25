# Analyze PNG images: size, palette, and find stone-wall-colored clusters on the map.
import struct, zlib, sys, os

def load_png(path):
    with open(path, "rb") as f:
        data = f.read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a png"
    pos = 8
    width = height = bitdepth = colortype = None
    idat = b""
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos+4])[0]
        ctype = data[pos+4:pos+8]
        chunk = data[pos+8:pos+8+length]
        if ctype == b"IHDR":
            width, height, bitdepth, colortype = struct.unpack(">IIBB", chunk[:10])
        elif ctype == b"IDAT":
            idat += chunk
        elif ctype == b"IEND":
            break
        pos += 12 + length
    raw = zlib.decompress(idat)
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[colortype]
    stride = width * channels
    out = bytearray(width * height * channels)
    prev = bytearray(stride)
    p = 0
    for y in range(height):
        ftype = raw[p]; p += 1
        line = bytearray(raw[p:p+stride]); p += stride
        if ftype == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i-channels]) & 255
        elif ftype == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif ftype == 3:
            for i in range(stride):
                a = line[i-channels] if i >= channels else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif ftype == 4:
            for i in range(stride):
                a = line[i-channels] if i >= channels else 0
                b = prev[i]
                c = prev[i-channels] if i >= channels else 0
                pp = a + b - c
                pa, pb, pc = abs(pp-a), abs(pp-b), abs(pp-c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        out[y*stride:(y+1)*stride] = line
        prev = line
    return width, height, channels, out

def is_wall_gray(r, g, b):
    # stone walls: low saturation, mid brightness
    mx, mn = max(r, g, b), min(r, g, b)
    return (mx - mn) < 26 and 70 <= mx <= 205

def is_wood(r, g, b):
    return r > 60 and r > g > b and (r - b) > 25 and r < 200

def analyze(path, label):
    w, h, ch, px = load_png(path)
    print(f"== {label}: {w}x{h} ch={ch}")
    wall_min = [w, h]; wall_max = [0, 0]; wall_n = 0
    wood_min = [w, h]; wood_max = [0, 0]; wood_n = 0
    colors = {}
    step = 2
    for y in range(0, h, step):
        for x in range(0, w, step):
            i = (y * w + x) * ch
            r, g, b = px[i], px[i+1], px[i+2]
            if ch == 4 and px[i+3] < 128:
                continue
            colors[(r // 32 * 32, g // 32 * 32, b // 32 * 32)] = colors.get((r // 32 * 32, g // 32 * 32, b // 32 * 32), 0) + 1
            if is_wall_gray(r, g, b):
                wall_n += 1
                if x < wall_min[0]: wall_min[0] = x
                if y < wall_min[1]: wall_min[1] = y
                if x > wall_max[0]: wall_max[0] = x
                if y > wall_max[1]: wall_max[1] = y
            elif is_wood(r, g, b):
                wood_n += 1
                if x < wood_min[0]: wood_min[0] = x
                if y < wood_min[1]: wood_min[1] = y
                if x > wood_max[0]: wood_max[0] = x
                if y > wood_max[1]: wood_max[1] = y
    if wall_n > 50:
        print(f"  gray-stone cluster: n={wall_n} bbox x[{wall_min[0]}..{wall_max[0]}] y[{wall_min[1]}..{wall_max[1]}]")
    if wood_n > 50:
        print(f"  wood cluster:       n={wood_n} bbox x[{wood_min[0]}..{wood_max[0]}] y[{wood_min[1]}..{wood_max[1]}]")
    top = sorted(colors.items(), key=lambda kv: -kv[1])[:8]
    print("  top colors:", ", ".join(f"#{r:02x}{g:02x}{b:02x}({n})" for (r, g, b), n in top))

base = r"d:/Товер_Дефенс/_extracted_graphics"
analyze(base + "/pixel_art_pack/pixel_native/map/castle_map.png", "castle_map")
analyze(base + "/pixel_art_pack/pixel_native/map/castle_map_wood.png", "castle_map_wood")
